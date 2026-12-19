# Astronomical Sky – Celestial Atlas

Status: in development on `feature/celestial-atlas` (base `ca304e08`, 2026-12-19). Not merged, no version change.
Builds on Stage IV (Planetarium, [astronomical-sky.md §14](astronomical-sky.md#14-etapa-iv--planetarium-koncepce-a-plán-vedoucí-2026-12-14)), the Sky Date bar and the camera-override interface from Maintenance VIII-C.

## 1. Goal

A pre-reader who knows the planets and roughly their order finds them in the real sky alone: see a picture, tap it, the view turns there, look through the telescope. No tasks, no points, no text needed. The atlas connects what the Planetarium already does; it is not a new simulation.

## 2. Inventory (verified at `ca304e08`)

| Object | Position source | Drawn in the sky | Telescope | Consequence for the atlas |
|---|---|---|---|---|
| Sun | `SunMoon.sun_state` | disc | iris closes within 8° (`sky_telescope.gd` `sun_blocks_aim`) | catalog + orientation only |
| Moon | `SunMoon.moon_state` | disc with phase | real view, 2K texture | full support |
| Mercury, Venus, Mars, Jupiter, Saturn | `Planets.all_planets` | point (`PlanetLayer`) | true disc + stylized detail | full support |
| Uranus, Neptune | `Planets.all_planets(include_outer = true)` | never (telescope-only) | true disc + stylized detail; in the true view also a star-like point in the planet's tint (the disc is ~1 px) | full support via the telescope; status `telescope_only` when the telescope shows them, else `faint` |
| Earth | – | – | – | list entry "our home" |
| Polaris | star catalog, HR 424 | star | real view | find + telescope |
| Pleiades | stars within 1° of J2000 56.85°, +24.117° | stars | real view, 24 stars to mag 8 at a 3° field | find + telescope |

Other relevant facts:

- `AstronomicalSky.visible_sky_objects()` reports only what is visible now; the explorer clears a selection that leaves that list. The atlas needs a target that survives below the horizon, so it has its own target next to `selected`.
- `SkyExplorer.update_camera` already repaints the overlay every frame while observing and already has one eased glide (`_goto_north`).
- The right HUD column is full. The left side above the back arrow is free.
- Game visibility is decided by `SkyVisibility.evaluate` + `PlanetLayer.object_alpha`. In manual phases the Sun altitude is pinned (evening/morning −3.5°, night −25°).

## 3. Architecture

```
scripts/astronomy/celestial_catalog.gd    static entries, no positions
scripts/astronomy/celestial_resolver.gd   pure: context + catalog -> state per object
scripts/astronomy/observation_finder.gd   pure, incremental: next good time for one object
scripts/view3d/celestial_guide.gd         owned by SkyExplorer: target, marker mode, cached states
scripts/view3d/celestial_markers.gd       marker geometry, label layout, drawing
scripts/view3d/celestial_atlas_panel.gd   the atlas shelf (layout, input, drawing)
data/astronomy/atlas/                     generated pictures + manifest
```

Rules:

1. **One source of truth.** Positions come only from `SunMoon`, `Planets`, `StarCatalog` and `SkyMath`; visibility only from `SkyVisibility` and the shared alpha rule. The resolver combines them and contains no astronomical formulas.
2. **Static and dynamic stay apart.** The catalog knows nothing about time; the state knows only the object id.
3. **One camera path.** Turning to an object is the generalized `_goto_north` glide in `SkyExplorer`. New files never touch `Camera3D` or `ViewMode` internals; they ask the explorer for projection.
4. **No cost when unused.** No nodes, textures or ephemeris work outside the Planetarium. With markers off, the atlas closed and no target, the guide does nothing per frame.
5. **Lazy ephemerides.** At most one planet batch per 60 s of sky time and 250 ms of real time (the limits `PlanetLayer` uses); directions are rotated between samples.

### 3.1 Catalog entry

`id` (equal to the existing descriptor id: `sun`, `moon`, `planet:mars`, `star:hr424`; new `earth`, `cluster:m45`), `category` (`sun_moon`, `planets`, `stars`), `name_key` (names stay in `SkyPicker.NAMES`), `solar_order` (1–8, else 0), `fact_cs`, `warning_cs` (Sun only), `picture`, `marker` (`gold`, `silver`, `dashed`, `north`, `sun`, `none`), `telescope` (`detail`, `field`, `blocked`, `none`), `telescope_field_deg`, `find` (bool), `voice_key` (reserved, no recordings now). Field values: 1.5 for Moon, Polaris and the (blocked) Sun, 3.0 for the Pleiades, 0.8 for the seven `detail` planets — used when the atlas hands a planet over; the strongest magnification that keeps the full eyepiece (below it the camera FOV floor shrinks the porthole and the planet gets no bigger); the regular telescope button keeps the 1.5 default.

### 3.2 Object state

`id, dir, alt_deg, az_deg, vmag, angular_radius_deg, visibility 0..1, status, telescope_ok`.

| `status` | Meaning | Pictogram |
|---|---|---|
| `visible` | above the horizon and the game draws it clearly | open eye |
| `faint` | above the horizon, washed out by twilight, daylight, Moon, weather or haze | half-closed eye, cloud when weather is the reason |
| `below` | below the horizon | object under a horizon line |
| `telescope_only` | above the horizon, never visible to the naked eye (Uranus, Neptune), and the telescope shows it under the one shared rule (`SkyVisibility.outer_planet_telescope_shown`: astronomical mode, planets on, past the planet gate, clear of the Moon (physical semidiameter ~0.26°, not the drawn decorative Moon) and the Sun cone, inside the telescope magnitude limit min(8, naked-eye limit + 2) with live sky/weather/moonlight) | small plain telescope |
| `home` | Earth | house |

Being above the horizon is never presented as being visible.

The Sun and Moon read `below` only below the horizon and only when their shared drawn-disc strength (`SkyVisibility.sun_disc_strength` / `moon_disc_strength` — exactly the renderer's fade × weather × brightness formulas, which hide the disc instance at strength ≤ 0.015) reaches that hidden threshold. In the fade band (Sun −2…−0.2°, Moon −1.5…0°) on a clear sky the atlas reports `faint` (the Sun just below the horizon can even read `visible`); in fog the same altitude reads `below` because the renderer draws nothing there. Above the horizon a weather-hidden disc stays `faint` with the cloud.

## 4. UI

### 4.1 Layout variants

| Variant | For | Against |
|---|---|---|
| **A – bottom shelf (chosen)** | one row reads as the Solar System from the Sun outwards; same place and material as the Sky Date card; covers only the landscape | needs a second row on narrow screens |
| B – side drawer | big tiles | order runs vertically, covers a third of the sky, collides with the HUD columns |
| C – centred card | biggest pictures | hides the sky, so "tap and watch the view turn" is lost |

Shelf: one row with the Sun, the eight planets in order, a gap, the Moon, Polaris and the Pleiades. Tapping a picture selects it and opens a strip above the row: larger picture, name, one sentence, and big picture buttons **Find in the sky**, **Telescope** and, when the object cannot be seen now, **Find a good time**. The shelf and the Sky Date card never show together.

On narrow corridors the row wraps before any tile drops below the 48 px (scaled) minimum: Sun + planets over the rest when nine fit, otherwise balanced rows in catalog order (Sun first); tiles shrink below the minimum only when the card height forces it. Every tile and strip button always lies inside the card. A tile whose object is below the horizon is darkened only to 0.8, so every planet stays recognizable by its look; the badge carries the state.

### 4.2 Buttons

Left column above the back arrow: **atlas** (a filled golden Sun with two elliptical orbits and two coloured planet dots — the Solar System) and **markers** (Saturn with a real elliptical ring, front part in front of the globe and back part behind it, inside the corner brackets; off → symbols → symbols + names, state shown by the icon itself). The two icons must read apart at a glance. Hidden in the telescope.

### 4.3 Markers

Gold ring (planets), silver ring (Moon), dashed light-blue ring (Pleiades), small compass star (Polaris), warm rayed ring (Sun). Only objects with status `visible` get a marker; the selected target also gets one when `faint` or `telescope_only`, drawn thinner. With markers off, only the selected target is ringed, and only while the shelf is open, so that the child sees which dot was found. Nothing below the horizon or behind the camera. Ring radius = apparent radius + a margin, with a minimum. No blinking, no glow; one 0.35 s settle when selected.

Labels have a fixed order of candidate sides and keep their side until it collides (hysteresis), so they do not jump while the sky turns. Markers fade in after the telescope closes.

A tap within a finger-sized area (at least 44 logical px) of a marker selects the object and glides to it. With markers off, tapping works exactly as before.

### 4.4 Find

One glide of about 1 s with ease in/out, the short way across azimuth 0/360. Any touch, drag, pinch or wheel interrupts it. A finger held on the shelf and a finger on the sky never combine into a tap: the sky finger may drag but does not tap, a shelf press during a sky touch activates nothing, and any shelf press stops a running glide; a lost release cleared through the usual cancel paths unblocks everything again. An object whose status is `below` turns the view to its azimuth just above the horizon (anything still drawn, e.g. the Sun in its disc-fade band, is aimed at directly), and the state pictogram explains why it is not there.

### 4.5 Telescope

Planets open the stylized detail directly (the reward for a child). In the true view a round rim toggle (≥ 64 px, NE rim spot: the planet's atlas picture with a magnifier-plus) appears when a detail planet is tracked or nearest inside the field; in the detail the same spot shows a magnifier-minus button back to the true view. It is hidden while the iris is closed or the planet is below the horizon. Back from a detail opened straight from the atlas goes to the sky with the atlas open (no stop at the dot); Back from a detail entered from the true view (tap, pinch or toggle) returns there — Escape and Android Back take the same steps. The atlas hand-over field is the derived full-eyepiece limit (0.8° in landscape from the eyepiece geometry): zooming out widens it, and for a tracked detail planet zooming in past that limit enters the detail (below it the porthole only shrinks); all other targets keep the 0.4° minimum. The true view itself stays astronomically exact. Moon, Polaris and Pleiades open the true view with a fitting field. Uranus and Neptune behave exactly like the other planets (detail, toggle, tracking) under the shared telescope rule of §3.2; the telescope button is enabled only when the rule shows them, and in the true view each also gets a star-like point in its own tint next to the ~1 px true disc, sized like a star of its magnitude (about 6 px for Uranus and 5 px for Neptune at a 1200 px viewport height, scaling with the height). The Sun has no telescope button and shows the safety sentence; the existing iris stays as the last guard — detail entry is refused (without side effects) when the planet itself sits inside the iris cone, whatever the current aim, and opens when the planet is clear of it. Marker mode is untouched by the telescope.

### 4.6 Compass

The existing disc shows the target as a coloured dot on its rim (hollow below the horizon). With markers on, the visible Moon and planets are small dots. No arrows at screen edges.

### 4.7 Good time

Geometry and visibility are evaluated for the displayed civil day from now on, then at most 60 following days, in 20-minute steps, on a `WorkerThreadPool` task with its own copy of the inputs (slicing over frames would take tens of seconds on the A7). It can be cancelled, and a result for another target or date is dropped. A candidate must be visible both with the real Sun altitude and with the pinned altitude of the manual phase the game would land in. Weather is not changed and is not predicted: the search assumes a clear sky. The result is only offered (Moon/clock picture + date and time); the sky moves only after the child taps it, as one undoable step.

The press itself is bound to what the button showed when the finger went down: a press that started as the search request (or while searching) can never accept a result that appears under the held finger, and an accept press only ever accepts the exact result JD it saw. A running search is cancelled and a finished result dropped as soon as its start inputs stop holding — place, style/moon/planet settings, or a manual phase change — or outside simple time bounds measured from the search start: now must not precede the start (minus one minute); a found result stays valid while its moment is still ahead, even if the date moved forward (e.g. an automatic season step); a "nothing found" result and a running search stay valid for one day. Accepting requires the still-valid finder result itself (exact JD) and a strictly future instant, never backwards. With planets disabled in the sky settings a planet reads `faint` and gets no clock button; the classic sky hides the button for every object, because nothing the atlas targets is drawn there. Uranus and Neptune likewise get no clock button while they read `telescope_only` with `telescope_ok` — the telescope already shows them, so there is no better time to find (one shared predicate with the finder).

## 5. Out of scope

New simulations, more deep-sky objects, planetary moons as targets, voice, travel, tasks.

## 6. Work split

| Package | Content | Worker |
|---|---|---|
| 1 | catalog, resolver, finder, `Main` entry point for a chosen instant, tests | Helium |
| 2 | pictures, guide, markers, buttons, glide, compass, telescope hand-over, atlas shelf, tests | Helium |
| 3a | captures, gallery, videos | Helium |
| 3b | benchmark scenarios, measurements on Tab A7 and PC | Ember 1.1 Max (Helium's weekly quota was nearly used up) |
| Review | independent, three rounds; two more on the final code | Sol 6.2 Medium |
| 4 | fixes of the review findings | Ember 1.1 Max (same reason) |
| 5 | finalization: detail toggle, distinct icons, brighter shelf pictures, shared disc strength, regression tests, final measurement | Ember 1.1 Max (Gemini unavailable) |

## 7. Results

**Tests.** `Full` on the final game code `72b69158`: 18 suites, 18 089 checks, 0 failed. Only documents, benchmark data and the capture tool changed after it. The `astronomy` suite contains `celestial_atlas_checks.gd` and `celestial_ui_checks.gd`; `view_ui` covers the round trip atlas, planetarium, telescope and cab.

**Performance** (whole frame, real traffic, mean / P95 in ms). Final data: [Tab A7](benchmarks/celestial-atlas-final-a7-2026-12-19.json) on `72b69158`. Earlier data on `6be7f01b`: [Tab A7](benchmarks/celestial-atlas-a7-2026-12-19.json), [PC](benchmarks/celestial-atlas-pc-2026-12-19.json).

| Mode, Tab A7 (limit P95 40) | Final | Earlier |
|---|---|---|
| Normal play, baseline `ca304e08` | 23.96 / 25.85 | 24.05 / 26.44 |
| Normal play, atlas | 23.93 / 25.88 | 23.97 / 26.24 |
| Planetarium, baseline | 22.38 / 24.70 | 22.64 / 25.80 |
| Planetarium, markers off | 23.66 / 26.38 | 23.10 / 25.60 |
| Symbols and names | 25.45 / 29.32 | 25.37 / 28.75 |
| Atlas open | 25.40 / 29.16 | 25.00 / 28.52 |
| Automatic turning | 25.54 / 30.27 | 25.40 / 30.03 |
| Telescope, enlarged detail | 21.53 / 24.79 | 21.50 / 24.95 |
| Telescope, true view with the toggle | 21.98 / 25.43 | - |
| Telescope, no target | 20.57 / 22.85 | - |

Each value is the average of two runs. Outside the Planetarium there is no measurable cost. With markers off the Planetarium costs about 1.3 ms of the mean (two buttons drawn in the overlay, 25 draw calls). PC P95 was at most 8.6 ms. Not measured: Moto G73 (not connected), symbols without names and the PC on the final code.

**Uranus and Neptune** (added before the release; final game code `f40971e9`). `Full` on `e72a95eb`: 18 suites, 18 844 checks, 0 failed; after it only the import setting of the Uranus map and benchmark evidence changed, `Astronomy` was repeated. Poles and radii equal NAIF `pck00010.tpc`; against JPL Horizons (22 instants, 1975-2035) the largest deviations are 0.002 % in diameter, 0.056 deg in the axis position angle, 0.0053 deg in position and 0.015 mag (Neptune) / 0.039 mag (Uranus) in brightness. Neptune's magnitude uses the time-dependent constant of Mallama & Hilton (2018) instead of the port's fixed one (0.13 mag off). Maps: Solar System Scope, CC BY 4.0, the same source as the other planets. Tab A7, two runs each ([data](benchmarks/celestial-atlas-outer-a7-2026-12-19.json)):

| Mode, Tab A7 | Before (`72b69158`) | With Uranus and Neptune |
|---|---|---|
| Normal play | 23.95 / 25.80 | 23.91 / 25.87 |
| Planetarium, markers off | 23.26 / 25.68 | 23.53 / 25.97 |
| Atlas open | 25.40 / 29.16 | 25.29 / 29.17 |
| Telescope, Saturn detail | 21.53 / 24.79 | 21.68 / 25.19 |
| Telescope, Uranus detail | - | 21.12 / 23.97 |
| Telescope, Neptune true view | - | 21.39 / 23.98 |
| The same in the fast automatic day (one run) | - | 21.59 / 23.87 |

Good time over one year (Dec 2026 - Dec 2027, 49 N 16 E): Uranus on 85 % of days, one gap of 54 days around its conjunction (May-June). Neptune on 59 % of days; it needs a dark sky without a bright Moon, and around its conjunction (7 March - 1 June 2027) the wait is up to 87 days, so the 60-day search may end with nothing found.

**Review.** Rounds 1-3 on the first version: one serious finding (a press made before a result was shown could accept it) and smaller ones, all fixed. Final round on the finished package: two medium findings (entering the detail checked the old aim instead of the planet's; a benchmark scenario did not follow the player's path) and two minor ones, all fixed. Re-check: safe to merge, two minor notes; the player guide was made precise, the other one is listed below.

**Review of Uranus and Neptune.** Sol: two medium findings (a tracked planet could reopen its detail after the telescope stopped showing it; atlas and telescope used a different Moon radius) and two minor ones, all fixed; the re-check approved the merge.

**Known limits.**
- In the true view Uranus and Neptune are points a few pixels wide; Uranus' rings are not drawn. Neptune's deep blue is the familiar enhanced colour of the source map; its real colour is paler.
- The Planetarium is available from evening to morning only, so the atlas cannot be opened in full daylight.
- The true telescope view keeps real sizes, so Saturn is tiny there; the toggle leads to the big picture. Around 2025 its rings are edge-on and almost invisible, which is correct.
- The toggle of a free telescope reads the planet cache refreshed five times a second, so after a change of date or planet settings it may be up to 200 ms late.
- Good time assumes a clear sky and looks at most 60 days ahead.
- Voice is prepared only by the `voice_key` field.

**Experience with workers.** Helium: packages 1 and 2 in about 35 minutes of wall time, clean structure, good pictures and captures, tests delivered without reminders. The lead found 17 points in package 2 (stale marker taps in the telescope, 5 Hz steps of the markers in the fast day, badges that did not match the concept), two regressions came with their fix and were corrected in the next round. It names its own gaps openly. The weekly Gemini quota went from 90 % to 98 %.

Ember, first version: careful fixes with failing tests first and reliable measurements, but slower, and once it ended its turn with a batch still running. Ember, finalization: the package took 24 minutes, one fix round after Sol's review about 20 minutes, the A7 measurement 24 minutes. It kept to the scope and the approved look, reused the existing detail mechanism, proved new tests on the old code and found a gap in the benchmark evidence by itself. Sol still found four items in its package (two medium); all were fixed in one round. Weak points: its first benchmark scenario did not follow the real player path, and Czech characters in JSON files were damaged again.

Ember, Uranus and Neptune: 36 minutes for the package, then 27 and 26 minutes for two fix rounds (lead, Sol). Solid work on the data: kernel and Horizons comparison, licences, known-answer tests. Weaker on its own visual control: it reported points of 6 px where one pixel was drawn, named files that did not exist, and missed a seam on Uranus that the lead then removed.
