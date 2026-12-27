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
- Pressing by real vehicles: the benchmark presses a made-up track, the drive itself connects it.
