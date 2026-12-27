# 3D field crops that lie down under a vehicle

2026-12-27, branch `feat/field-crops`, base `bd854b18`. Code: `scripts/view3d/field_crops.gd`.
Data: [benchmarks/field-crops-a7-2026-12-27.json](benchmarks/field-crops-a7-2026-12-27.json).

## Result

The 18 loose boxes of a field cell became rows of small clumps: dense golden grain in
summer (about half the height of a car), low shoots in spring, low stubble rows in
autumn, sparse tips in the snow in winter. The 2D fields are unchanged.

- A block of 8 x 8 cells is one MultiMesh and one draw call. Every normal points up and a
  clump lies down by a lower Y scale and a longer X axis along the drive, so its light always
  matches the ground and the shared material is enough (no custom shader).
- Detail by the distance of a block: full clump under 11 m, a clump of fewer and wider
  stalks behind it, from 16 m whole clumps drop out in 8 tiers down to 50 %, end at 42 m
  (winter 28 m). The change runs once per throttled `ModelLOD` pass.
- `press(from, to, half_width, age)` lays crops down, `step(delta)` holds them for 180 s and
  raises them over 40 s, `clear()` raises them at once. None of it enters
  `WorldView.signature()` or rebuilds anything.

## Measurement on Galaxy Tab A7

`stress` fixture, real clock, vehicles moving (the distance driven is in the data), 8 s per
case, order A/B/B/A. Two values are the first and the second pass. Provenance of both runs is
`verified`. The first run (`3735e382`) compared three densities, there named styles 3, 4 and 5;
`063917bf` kept style 4 as the only one (now style 3) and is the source of the winter and
pressing runs. Between the two only the look of a pressed trail and the lamp light on crops changed.

Summer, `stress` as it is:

| View | fields | mean ms | P95 ms | max ms | frames > 40 ms | frames | draws | triangles |
|---|---|---|---|---|---|---|---|---|
| near | boxes | 42.8 / 40.1 | 54.6 / 50.3 | 84.6 / 75.2 | 78 / 79 | 187 / 200 | 332 | 167023 |
| near | lean | 39.5 / 39.8 | 47.0 / 48.1 | 70.3 / 74.5 | 70 / 72 | 203 / 201 | 332 | 187953 |
| near | chosen | 41.9 / 39.7 | 53.4 / 45.1 | 72.6 / 73.8 | 77 / 69 | 191 / 202 | 332 | 193413 |
| near | rich | 40.2 / 39.7 | 51.4 / 47.7 | 72.7 / 71.8 | 70 / 68 | 199 / 202 | 332 | 207954 |
| cab | boxes | 41.8 / 43.8 | 57.5 / 55.7 | 90.0 / 80.0 | 81 / 90 | 192 / 183 | 264 | 154726 |
| cab | lean | 42.4 / 45.1 | 55.4 / 56.5 | 76.3 / 80.7 | 86 / 98 | 189 / 178 | 262 | 163782 |
| cab | chosen | 43.3 / 45.1 | 56.0 / 57.4 | 77.4 / 78.2 | 89 / 105 | 185 / 178 | 261 | 168001 |
| cab | rich | 45.5 / 45.5 | 57.9 / 56.3 | 81.4 / 81.9 | 99 / 102 | 176 / 176 | 261 | 176973 |
| driver | boxes | 45.5 / 42.0 | 56.8 / 50.5 | 74.2 / 74.5 | 110 / 128 | 176 / 191 | 405 | 201084 |
| driver | lean | 47.4 / 47.7 | 56.7 / 58.4 | 77.0 / 75.4 | 125 / 125 | 169 / 168 | 407 | 223623 |
| driver | chosen | 43.9 / 45.8 | 56.0 / 57.4 | 74.5 / 78.4 | 124 / 123 | 183 / 175 | 405 | 233989 |
| driver | rich | 48.0 / 47.8 | 57.8 / 57.7 | 77.6 / 76.8 | 127 / 127 | 167 / 168 | 406 | 254289 |

Summer, every cell except forest is a field:

| View | fields | mean ms | P95 ms | max ms | frames > 40 ms | frames | draws | triangles |
|---|---|---|---|---|---|---|---|---|
| near | boxes | 45.3 / 42.0 | 56.1 / 50.5 | 77.2 / 80.3 | 124 / 134 | 177 / 191 | 344 | 311496 |
| near | lean | 44.8 / 47.5 | 51.8 / 57.3 | 75.2 / 105.2 | 160 / 151 | 179 / 169 | 360 | 460078 |
| near | chosen | 48.0 / 45.2 | 57.4 / 54.5 | 78.9 / 79.6 | 151 / 159 | 167 / 178 | 361 | 497614 |
| near | rich | 50.9 / 52.4 | 65.6 / 64.9 | 86.8 / 83.3 | 144 / 144 | 158 / 153 | 361 | 610067 |
| cab | boxes | 47.5 / 48.5 | 59.3 / 59.4 | 99.4 / 92.3 | 107 / 115 | 169 / 165 | 263 | 226009 |
| cab | lean | 46.8 / 46.6 | 60.3 / 59.6 | 79.3 / 84.7 | 116 / 108 | 171 / 172 | 269 | 293329 |
| cab | chosen | 48.8 / 47.8 | 60.8 / 60.6 | 84.9 / 82.2 | 117 / 114 | 164 / 168 | 270 | 330755 |
| cab | rich | 46.6 / 48.5 | 59.6 / 60.6 | 84.6 / 84.5 | 109 / 120 | 172 / 165 | 267 | 403407 |
| driver | boxes | 49.0 / 51.9 | 60.0 / 60.2 | 74.5 / 76.1 | 133 / 133 | 164 / 155 | 419 | 335861 |
| driver | lean | 50.5 / 52.1 | 61.7 / 60.5 | 75.4 / 75.8 | 148 / 137 | 159 / 154 | 432 | 477902 |
| driver | chosen | 51.2 / 51.0 | 60.0 / 59.9 | 75.7 / 75.2 | 141 / 136 | 157 / 157 | 432 | 540344 |
| driver | rich | 51.1 / 51.7 | 60.1 / 61.4 | 74.9 / 75.1 | 144 / 138 | 157 / 155 | 432 | 676450 |

Winter, every cell except forest is a field:

| View | fields | mean ms | P95 ms | max ms | frames > 40 ms | frames | draws | triangles |
|---|---|---|---|---|---|---|---|---|
| near | boxes | 42.3 / 41.7 | 53.6 / 51.2 | 88.3 / 73.1 | 117 / 119 | 190 / 192 | 354 | 250558 |
| near | chosen | 41.2 / 46.9 | 49.9 / 56.9 | 74.1 / 69.5 | 114 / 116 | 195 / 171 | 359 | 238273 |
| cab | boxes | 48.5 / 43.7 | 65.2 / 56.9 | 104.9 / 80.4 | 109 / 123 | 165 / 183 | 277 | 215399 |
| cab | chosen | 46.7 / 47.4 | 59.1 / 60.2 | 79.3 / 91.5 | 112 / 109 | 172 / 169 | 274 | 204474 |
| driver | boxes | 51.3 / 51.7 | 59.7 / 60.6 | 79.1 / 79.2 | 139 / 143 | 156 / 155 | 426 | 297348 |
| driver | chosen | 51.8 / 51.8 | 60.3 / 59.7 | 77.1 / 77.3 | 135 / 142 | 155 / 155 | 433 | 293234 |

Chosen density minus boxes, mean / P95 in ms, averages of both passes:

- `stress`: near -0.6 / -3.2, cab +1.4 / +0.1, driver +1.1 / +3.0
- fields everywhere, summer: near +2.9 / +2.6, cab +0.3 / +1.3, driver +0.7 / -0.2
- fields everywhere, winter: near +2.1 / +0.9, cab +0.9 / -1.4, driver +0.3 / -0.1

**Reading.** The target was at most about +2 ms. It is exceeded in three places: the
P95 of the `stress` driver view (+3.0) and the near view of the all-fields world in summer
(+2.9 / +2.6) and, by a hair, in winter (mean +2.1). The *same* variant differs by up to
8.3 ms in P95 between its two passes, in summer and in winter,
so differences of this size cannot be told from noise in two passes: neither the excess nor
the gains are proven. The base itself is above 40 ms in P95 in all these views, and the
new fields do not change that. There are at most 17 more draw calls, triangles grow in summer (up to
+61 % in the all-fields world) and fall in winter.

The rich density was rejected (all-fields near view about +8 ms mean, +12 ms P95). Lean and
chosen cannot be told apart by time, so the fuller look won.

## Cost of pressing

Driver view, fields everywhere, a 19-unit wide track pressed in every frame:

| View | crops | mean ms | P95 ms | max ms | frames > 40 ms | frames | draws | triangles |
|---|---|---|---|---|---|---|---|---|
| driver | no pressing | 51.7 / 44.0 | 60.0 / 52.9 | 88.7 / 74.2 | 147 / 159 | 155 / 182 | 430 | 540439 |
| driver | pressing | 52.0 / 52.8 | 61.5 / 61.8 | 74.4 / 74.7 | 140 / 140 | 154 / 152 | 432 | 540293 |

Measured directly, `press` takes 0.095 ms per frame on average and 0.29 ms at most, with 179
clumps lying and 56 rising. The whole-frame averages differ by +4.5 / +5.2 ms, but that comes from the
second pass without pressing, which ran much faster than the first with the same content; the first pair differs by
+0.3 / +1.5 ms. The frame times alone therefore do not prove that pressing is free; the direct
time does show that its own CPU cost is small. The time of `step` was not measured separately.

Building the all-fields world takes about 2.6 s instead of 2.2 s in summer and 2.0 s instead of 2.2 s in winter
(cold). A warm rebuild takes the layout from the region cache.

## Tracks of a really driven car (Free Drive)

2026-12-27, branch `bench/drive-tracks-a7`, product code of `37488de1` (feat/drive-tracks).
Data: [benchmarks/drive-tracks-a7-2026-12-27.json](benchmarks/drive-tracks-a7-2026-12-27.json);
benchmark: `experiments/view3d/drive_tracks_bench.gd`, profiles `drive_tracks` and `drive_tracks_return`.

One live world, a car driven by `FreeDrive.step` at its full 88 units/s along loops over a
field of 19 x 8 cells, or a snowy meadow at the same place. 25 s are driven in advance and 3 s
discarded, then 20 s measured; the car covers about 1 760 units in every case and never leaves
its ground (a slowest `stress` pass 1 709). Three variants, in mirrored order (A/B/C/C/B/A in the field):

- **on**: the game.
- **nosample**: `free_drive.tracks = null`. The car itself still lays crops down
  (`drive_crops.gd`), so this alone would hide a part of the cost.
- **off**: the 3D view gets no tracks either; nothing is pressed.

The last column is the direct CPU time of all parts of the tracks. Differences are to `off`,
mean / P95. The frame guard is off, the picture 1280 x 768 in every case.

| Case | tracks | mean ms | P95 ms | difference | max ms | frames > 40 ms | draws | triangles | samples | CPU ms |
|---|---|---|---|---|---|---|---|---|---|---|
| regular, summer field, chase | on | 31.2 / 31.0 | 41.0 / 41.2 | +0.2 / -1.0 | 74 / 48 | 42 of 640 / 43 of 645 | 263 | 282780 | 372 | 0.37 |
| regular, summer field, chase | nosample | 30.9 / 30.8 | 40.8 / 41.2 | -0.1 / -1.1 | 48 / 56 | 42 of 647 / 47 of 650 | 261 | 281319 | 0 | 0.16 |
| regular, summer field, chase | off | 31.0 / 30.9 | 41.8 / 42.4 |  | 50 / 57 | 54 of 646 / 59 of 648 | 261 | 281182 | 0 | 0.01 |
| regular, summer field, cab | on | 26.1 / 25.7 | 31.7 / 30.6 | +0.9 / +1.2 | 59 / 38 | 4 of 767 / 0 of 779 | 257 | 241436 | 377 | 0.29 |
| regular, summer field, cab | nosample | 25.3 / 24.9 | 29.9 / 29.9 | +0.1 / -0.0 | 55 / 34 | 1 of 792 / 0 of 803 | 254 | 239438 | 0 | 0.14 |
| regular, summer field, cab | off | 25.3 / 24.8 | 29.6 / 30.2 |  | 35 / 45 | 0 of 791 / 1 of 808 | 254 | 239202 | 0 | 0.01 |
| regular, field, full ring, chase | on | 34.3 | 44.3 | +1.2 / +1.7 | 53 | 91 of 584 | 274 | 298915 | 2048 | 0.55 |
| regular, field, full ring, chase | off | 33.1 | 42.6 |  | 50 | 75 of 605 | 281 | 304054 | 0 | 0.01 |
| regular, snowy meadow, chase | on | 25.4 / 25.1 | 29.9 / 29.6 | +0.3 / +0.1 | 61 / 37 | 1 of 788 / 0 of 798 | 261 | 126094 | 376 | 0.17 |
| regular, snowy meadow, chase | off | 24.8 / 25.1 | 29.7 / 29.6 |  | 37 / 37 | 0 of 809 / 0 of 797 | 257 | 123683 | 0 | 0.01 |
| regular, snowy meadow, cab | on | 24.6 / 24.6 | 28.3 / 27.6 | -0.1 / -0.1 | 33 / 32 | 0 of 813 / 0 of 815 | 254 | 109508 | 377 | 0.16 |
| regular, snowy meadow, cab | off | 24.8 / 24.6 | 28.1 / 28.1 |  | 34 / 31 | 0 of 809 / 0 of 813 | 251 | 107283 | 0 | 0.01 |
| regular, snow, full ring, chase | on | 26.7 | 34.0 | +1.0 / +2.6 | 47 | 6 of 750 | 277 | 138261 | 2048 | 0.19 |
| regular, snow, full ring, chase | off | 25.6 | 31.3 |  | 39 | 0 of 780 | 269 | 135494 | 0 | 0.01 |
| stress, summer field, chase | on | 39.7 / 38.8 | 45.3 / 45.5 | -1.1 / -6.1 | 57 / 61 | 234 of 505 / 163 of 516 | 290 | 292255 | 367 | 0.33 |
| stress, summer field, chase | nosample | 40.4 / 40.8 | 46.1 / 53.8 | +0.3 / -1.5 | 54 / 67 | 291 of 496 / 234 of 491 | 286 | 289507 | 0 | 0.16 |
| stress, summer field, chase | off | 41.8 / 38.9 | 57.8 / 45.1 |  | 63 / 50 | 239 of 480 / 240 of 515 | 286 | 287939 | 0 | 0.01 |
| stress, summer field, cab | on | 38.6 / 39.1 | 45.5 / 43.1 | +0.3 / +0.3 | 56 / 47 | 202 of 519 / 173 of 512 | 279 | 247456 | 367 | 0.33 |
| stress, summer field, cab | nosample | 39.1 / 39.1 | 43.6 / 43.5 | +0.6 / -0.5 | 48 / 47 | 175 of 513 / 194 of 512 | 276 | 245544 | 0 | 0.15 |
| stress, summer field, cab | off | 39.2 / 37.8 | 45.4 / 42.6 |  | 67 / 48 | 147 of 510 / 125 of 530 | 276 | 245376 | 0 | 0.01 |

**Verdict.** In ordinary driving the tracks cost less than 1 ms of the mean: -0.1 to +0.9 ms in
`regular`, -1.1 to +0.3 ms in `stress`. Passes of the same variant differ by up to 0.5 ms (mean)
in `regular` and 2.9 ms (mean) and 12.7 ms (P95) in `stress`, so only the +0.9 ms of the field from
the cab stands out of the noise. Direct CPU time is 0.3 to 0.4 ms in a field and 0.2 ms on snow:
in the field about half is laying the crops, the rest the ribbon with its bed and the samples.
P95 is under 40 ms from the cab and on snow; in the field from the chase camera it is 41 ms with
the tracks and 42 ms without them, and in `stress` 43 to 58 ms in all variants.

A full ring (2 048 samples) adds +1.2 / +1.7 ms in the field and +1.0 / +2.6 ms on snow, one pass
each. Of that 0.55 and 0.19 ms is measured CPU (crops 0.34 ms in the field); the rest is drawing
or noise and was not separated. It is an artificial state: at full speed ordinary loops give 7 to 8 samples
per second, about 1 700 in the 220 s of their life. Only full lock all the time fills the ring.

### Back from the map to 3D

The game's own way with its preparation. `off` and the edited world have two passes, `kept` four, the other `on` rows six.
"First" is the time from the tap to the first 3D picture.

| Return | tracks | first ms | next frame ms | ribbon, longest ms | crops, longest ms | longest under the notice ms |
|---|---|---|---|---|---|---|
| full ring, world unchanged | on | 133 / 128 / 128 / 135 / 127 / 134 | 61 / 72 / 55 / 48 / 64 / 58 | 40.4 | 6.7 | no notice |
| full ring, world unchanged | off | 93 / 93 | 24 / 22 | 0.0 | 0.0 | no notice |
| full ring, world unchanged | kept | 173 / 81 / 116 / 77 | 63 / 21 / 22 / 20 | 0.2 | 0.3 | no notice |
| full ring, world edited | on | 55 / 64 | 39 / 33 | 34.4 | 4.4 | 224 |
| full ring, world edited | off | 49 / 48 | 53 / 52 | 0.0 | 0.0 | 227 |
| 250 s on the map | on | 127 / 128 / 117 / 118 / 121 / 118 | 74 / 66 / 68 / 72 / 65 / 67 | 0.1 | 34.9 | no notice |
| 250 s on the map | off | 82 / 82 | 19 / 23 | 0.0 | 0.0 | no notice |
| 250 s on the map | kept | 92 / 94 / 93 / 93 | 25 / 22 / 23 / 22 | 0.1 | 0.1 | no notice |

- **World unchanged:** there is no preparation and no notice, so the work is visible. The ribbon
  takes 34 to 40 ms at once, and the first picture comes after about 130 ms instead of 93 ms; the
  next frame takes 48 to 72 ms instead of about 23 ms. Nothing moves before the first picture, so
  this is a slower answer to the tap rather than a jerk, but it is above 100 ms.
- **World edited:** the ribbon is written under the notice. The longest frame there (about 225 ms) is
  the rebuild and is the same without tracks. The crops follow in small steps of at most 4.4 ms.
- **After more than four minutes on the map** all crops (about 2 700) stand up in one frame:
  34 to 35 ms, first picture after 117 to 128 ms instead of 82 ms, again without a notice.

**Proposal, not in production:** let the hidden 3D view follow on the map, in `Main._process`
next to `_drive_tracks_2d.sync()`: `_sync_drive_tracks(null)` of an already built view. Nothing
then waits for the return (row `kept`). After a long stay the first picture came after 92 to 94 ms and the next
frame took 22 to 25 ms, in all four passes. With a full ring two passes gave 77 and 81 ms, but
the other two 116 and 173 ms, for a reason not found (the parts themselves took 0.3 ms), so there the gain is not
proven. On the map it took at most 0.7 ms (ribbon) and 8.4 ms (crops) in a frame, with time running
30 to 60 times faster than in play. It would be worth it only for the smoother answer; the present state is no blocker.

## Shimmer

Two pictures from places 1 cm apart, distant part of the field (`tools/field_crops_capture.gd
--shots=shift`), mean change of brightness and share of clearly changed pixels, boxes → crops:
spring .024 / 9.5 % → .036 / 2.2 %, summer .021 / 8.8 % → .037 / 3.0 %, autumn .019 / 8.1 % →
.040 / 5.0 %, winter .014 / 5.6 % → .010 / 0.8 %. Clear jumps fall in every season; the mean
change rises except in winter, because the detail is finer.

## Found on the way

- The key of a cached scenery region held no coordinates, so two alike regions shared one
  entry and the second was drawn at the place of the first. This is older than the crops. In
  `stress` no field chunk was affected (the numbers above hold), but 3 of 9 blocks of the open
  meadow were, and 3 of 4 in an empty world: their tufts and flowers were missing. With
  the key fixed, `stress` has the same draw calls and at most 0.2 % other triangles in three PC
  views. The fix was not measured again on the tablet.
- Meadow washes showed through the field tiles; the new tile lies above them. Forest tiles
  have the same layering and were left as they are.

## Not verified

- Moto G73, and how the change of detail looks in motion on the tablet screen.
- Tracks of Free Drive on Moto G73, and the look of the return from the map on the tablet screen.
