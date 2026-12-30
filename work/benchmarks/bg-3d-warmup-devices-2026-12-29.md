# Background 3D shader warm-up on Galaxy Tab A7 and Moto G73 5G

**2026-12-29** (the A7 runs shortly after midnight), branch `perf/bg-3d-warmup`, code `7c3b8413`. Measurement only: nothing in `scripts/` was changed for it. Data: [`bg-3d-warmup-devices-2026-12-29.json`](bg-3d-warmup-devices-2026-12-29.json).

## Conclusion

- **Neither device stays smooth on the 2D map during a cold warm-up.** The A7 freezes for up to 1.75 s at a time, like the G73, and for longer in total: 37 s of the first 71 s.
- **The problem it solves happens once.** With the disk cache filled, 3D opens in about 6 s on the A7 without any warm-up, and its longest frame is 517 ms.
- **It costs memory on every launch it runs in:** about 145–155 MB more on the map and 65 MB more in 3D on the A7.
- **Recommendation:** do not run it on the playable map on either device. Gating only PowerVR would leave the A7 with the same freezes.

## Cold run, village world

| | A7, Adreno 610 | G73, PowerVR BXM-8-256 |
|---|---:|---:|
| Warm-up runs / control runs | 3 / 3 | 1 / 1 |
| Steps done | 45/45 | 33/33 |
| Time of all steps | 36.6–36.7 s | 22.4 s |
| Longest step | 1,735–1,745 ms | 1,709 ms |
| Main loop start → done | 71–72 s | 45 s |
| 2D frames over 100 ms | 41 | 27 |
| 2D frames over 300 ms | 35 | 23 |
| 2D frames of 1 s and more | 18 | 10 |
| Worst 2D frame | 1,750 ms | 1,693 ms |
| 2D time in frames over 100 ms | 36.8 s | 21.9 s |

The first frames include about 217 ms of world loading. The A7 has 12 steps more: six for the sky and six for the walking figures. PowerVR never plans these (VLACKY-5).

| Entering 3D, village | A7 after warm-up | A7 control | G73 after warm-up | G73 control |
|---|---:|---:|---:|---:|
| First overview, longest frame | 300–333 ms | **17,917–17,950 ms** | 199 ms | **15,616 ms** |
| Tap → first 3D picture | 5.8 s | **23.9 s** | about 4.4 s (inferred) | **19.0 s** |
| First cab, longest frame | 3,816–3,867 ms | 3,817–3,884 ms | 2,672 ms | 3,518 ms |
| Tap → cab picture | 3.9 s | 3.9–4.0 s | 2.8 s | not usable |
| Second 3D entry, longest frame | 117–167 ms | 167 ms | 50 ms | 83 ms |
| Second entry, tap → 3D picture | 0.2 s | 1.7 s | not measured | not measured |

- The second entry of the A7 control waited for one warm-up step that had started on the map (1.7 s). The step delays the child exactly when it touches the screen.
- The warm-up does not help the first cab on the A7. The sun shadow is left out on purpose there (`warm_cab_shadows_on_map = false`); `true` was not measured.
- G73: the cab was tapped inside the entry freeze in the control, so only the length of its frame is valid.

### Town world, A7

| | After warm-up (2 runs) | Control (2 runs) |
|---|---:|---:|
| First overview, longest frame | 783 ms | 18,084–18,217 ms |
| Tap → first 3D picture | 8.9 s | 26.4–27.2 s |
| First cab, longest frame | 4,100–4,167 ms | 6,117–6,183 ms |
| Second 3D entry, longest frame | 200 ms | 200–217 ms |

The warm-up itself was the same as in the village: 45/45, 36.5 s, longest step 1,736–1,760 ms, 35 frames over 300 ms.

## Later launches: disk cache filled (A7, village, one run each)

| | With warm-up | Without |
|---|---:|---:|
| Time of all steps / longest step | 1,452 ms / 45 ms | – |
| Worst 2D frame after loading | 67 ms | 34 ms |
| First overview, longest frame | 317 ms | 517 ms |
| First cab, longest frame | 200 ms | 100 ms |

## Memory, A7 (total PSS, MB)

| | Village, warm-up | Village, control | Town, warm-up | Town, control |
|---|---:|---:|---:|---:|
| Map, before | 277 | 278 | 283 | 282 |
| Map, after warm-up | **420** | – | **437** | – |
| 3D overview | 536 | 472 | 560 | 494 |
| Cab | 550 | 484 | 574 | 511 |

One run per column. An additional village warm-up run gave 278 / 426 / 542 / 552. The tablet has about 2.7 GB. The control overview and cab were read before anything else was warmed.

## What the time goes to

- Entering 3D has two parts. About 6 s on the A7 (village) is preparing the scene behind the panel "Připravuji 3D krajinu…", in pieces of up to about 300 ms. The warm-up does not shorten this part. The other 18 s is one frame compiling shaders.
- The warm-up spends 37 s to save those 18 s: it also compiles what this world does not draw at first.
- The last 12 steps of the A7 took about 11.4 s: the six walks about 7.9 s, the six sky steps about 3.4 s. **Inferred** by matching the freezes with the order of the plan; single steps are not logged.

## Proposal (not implemented)

1. Turn the warm-up on the map off on both devices, and keep the module for the next step.
2. On a cold first entry, draw the shaders **that the loaded world really uses** one by one behind the existing panel, with the progress moving. The wait stays about as long as today (about 24 s on the A7), but the picture is alive and it happens once. Moving the whole present list there would make it about 43 s.
3. Release the kept materials after that entry and check that the 145–155 MB do not stay.
4. The first cab needs its own answer: the same panel, or its shadow steps added to the first entry (at least 4 s more on the A7).

Before 2: log the time of every step, so that the list is trimmed by measured numbers.

## Method and limits

- The real game in the benchmark package, a debuggable build of `7c3b8413`. `pm clear` before every cold run, then the same saved world.
- Frames: the times SurfaceFlinger showed them. First 3D picture: a screen recording synchronised with the frames (A7); in the A7 control it agrees with the end of the long frame within 0.1 s. The tap is timed when it is sent and arrives up to 0.1 s later.
- Control: a finger held on the already chosen map button keeps the warm-up from starting, then 3D is tapped.
- The A7 recording and memory runs are separate from the pure frame runs. Battery 28–29 °C, thermal status 0.
- Four A7 runs are left out of the tables, with reasons in the JSON (`excluded`).
- No crash, GL, shader or script error in any log. G73: one run per mode, memory not measured.
- Not measured: the cab shadow option, snow, fog and night, other worlds, a system update that empties the cache.
