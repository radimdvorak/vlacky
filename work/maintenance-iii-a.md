# Výsledky Maintenance III-A – Architektura a udržovatelnost

- **Datum:** 2026-12-07
- **Větev:** `maintenance/iii-a-architecture` (nad `main` @ `0949dd7270c358df00eb2265b2f7c12b30e9a72e`)
- **Stav:** dokončeno, nezávisle zrevidováno (Codex Sol 6.2 Medium), ověřeno plnou sadou `Full` i simulacemi; **čeká na schválení uživatele před sloučením do `main` a před zahájením Maintenance III-B**.
- **Formát uložených světů:** beze změny (`WorldStore.VERSION := 40`, beze změny JSON klíčů, bez dopadu na `user://world.json`).

---

## 1. Stav dokončení kroků III-A1 až III-A5

| Krok | Oblast | Commit | Stav | Delegováno |
|---|---|---|---|---|
| **III-A1 (A1)** | Rozpojení preload cyklu `boat.gd → view3d/world_view.gd`, extrakce `world_scale.gd` a `boat_wake.gd` | `1192d3a` | Hotovo | Antigravity (`gemini-4-hydrogen`, High) |
| **III-A2 (A3)** | Odstranění prokazatelně mrtvého 3D kódu, zrušení obrácené závislosti `tests/ → experiments/` | `48f0a25` | Hotovo | OpenCode (`deepseek-v4.1-flash`, High) |
| **III-A4 (A4)** | Lokální náhrada `cells.has()` slovníkem `seen` v `_segment_cells` a `_dda_cells` + regrese + benchmark | `4a240f9` | Hotovo | Claude (`haiku`, High) |
| **III-A3 (A2, A9)** | `Main.is_editing()`, `Main.is_pointer_busy()`, jednoznačné `crossings` se zachováním kompatibility, `assert(model == world_state)`, sekční hlavičky `main.gd` | `ac8c76f` | Hotovo | Claude (`sonnet`, High) |
| **III-A5 (A7)** | `feature_kinds.gd`, `device_profile.gd`, pojmenované konstanty v `ui/icons.gd`, `BusTerminalArt.FOLIAGE`, `Weather.is_cloudy()` | `f533372` | Hotovo | Claude (`sonnet`, High) |
| **Review opravy** | Zapracování všech 4 nálezů nezávislého review (1 P2 + 3 P3) | `377df5e` | Hotovo | Review: Codex (`gpt-6.2-sol`, Medium) |
| **Runner timeouty** | Doplnění realistických limitů `building = 90`, `world_input = 60` v `tests/run.ps1` | `d29ccc7` | Hotovo | Vedoucí (2 řádky v `tests/run.ps1`) |

---

## 2. Architektonické změny a přínos pro člověka i AI agenty

- **Čisté směrování závislostí (`scripts/world_scale.gd`, `scripts/boat_wake.gd`):** simulace lodí (`boat.gd`) již nenačítá 3D renderer (`view3d/world_view.gd`, `view3d/boat_models.gd`). Měřítko i 2D geometrie brázdy jsou neutrální moduly bez 3D uzlů a materiálů; `WorldView.SCALE` a `BoatModels.wake_hull()` zůstávají 100 % zpětně kompatibilní.
- **Jednoznačné kontrakty na `Main` a `WorldState`:**
  - `Main.is_editing()` sjednocuje přesně 10 editačních příznaků pro `main.gd`, `figure_walks.gd` a `produce_takers.gd`; `Main.is_pointer_busy()` odděleně zapouzdřuje 4 příznaky pro `road_traffic.gd` (bez směšování významů).
  - Tři dříve stejnojmenná pole `crossings` mají jednoznačná kanonická jména (`WorldState.road_crossings`, `Roads.rail_crossings`, `Walkways.pedestrian_crossings`), přičemž `Roads.crossings` a `Walkways.crossings` zůstávají jako identitu zachovávající GDScript property (ověřeno přes `is_same` v `tests/world_input_test.gd`).
  - `assert(model == world_state)` v `Main._ready()` a v `_ready()` čtyř vrstev (`landscape`, `streams`, `walkways`, `roads`) při `world != null` zachytí chybně připojenou vrstvu bez narušení samostatných testovacích instancí.
  - Opraveno 16 sekčních hlaviček v `scripts/main.gd` (odstraněn mojibake i nesoulad názvů sekcí s funkcemi pod nimi).
- **Sdílené neutrální konstanty bez falešného sjednocování:**
  - `scripts/feature_kinds.gd`: sjednoceny jen prokazatelně shodné skupiny (`ROAD_BUILDINGS`, `LANDSCAPE_BUILDINGS`, `BUS_STOPS`); odlišné seznamy (`cargo.gd`, `bus_terminal.gd`, `roads.gd`, `selection_hint.gd` aj.) zůstaly samostatně.
  - `scripts/device_profile.gd`: sjednocena detekce a profily Android GPU (`PowerVR BXM-8-256`, `Adreno (TM) 610`) při zachování obou původních normalizací (`normalize_gpu` pro `painted_ground`, `compact_gpu` pro tabulky `ANDROID_GPU_FACTORS` / `ANDROID_GPU_STILL_FACTORS`, kde klíč `"ADRENO(TM)610"` rozlišuje `"Adreno (TM) 610"` vs. `"Adreno 610"`). Všechny veřejné statické metody na `SurfaceDetails`, `ShadowCompatibility` a `ViewMode` zůstaly zachovány.
  - `scripts/ui/icons.gd`: 56 pojmenovaných konstant pro všechny klíče v `TEXTURES`, převedena statická volání v `toolbar.gd`, `view_mode.gd`, `cab_picker.gd`, `vehicle_controls.gd`, `music_controls.gd`, `placement_preview.gd`, `remove_target.gd` a `house_rotation.gd`.
  - `BusTerminalArt.FOLIAGE` odkazuje na sdílenou paletu `PlaygroundArt.FOLIAGE`; `Weather.is_cloudy()` nahrazuje duplicitní výčet `["rain", "snow", "fog"]` v `ground_shadows.gd` a `world_view.gd`.

---

## 3. Preload cykly před vs. po

| Metrika (`scripts/**/*.gd`, `preload` + `load` + `extends`) | Před (`0949dd7`) | Po (`f533372`) |
|---|---|---|
| Silně souvislé komponenty (SCC) / cykly v `scripts/` | 1 SCC (6 elementárních cyklů; audit A1 uváděl 3 hlavní cesty přes `boat.gd → view3d/world_view.gd`) | **0** |
| Závislosti `boat.gd → view3d/` | 2 (`world_view.gd`, `boat_models.gd`) | **0** |
| Obrácené závislosti `tests/ → experiments/` | 1 (`tests/painted_view_checks.gd:86`) | **0** |
| Počet `.gd` souborů / hran v `scripts/` | 138 / 386 | 142 / 405 (4 nové `.gd` + 4 unikátní `.uid`) |

*Poznámka z nezávislého review:* mimo `scripts/` zůstává starší testovací cyklus mezi `tests/boat_checks.gd:65` a `tests/boat_stream_checks.gd:11` (nebyl předmětem A1).

---

## 4. Přístupy `world._*` před vs. po

| Metrika (`\bworld\._[A-Za-z0-9_]+\b` v `scripts/`) | Před (`0949dd7`) | Po (`f533372`) | Změna |
|---|---|---|---|
| Celkem přímých přístupů `world._*` | 1 114 (46 souborů) | **1 090** (46 souborů) | **−24** (−10 `figure_walks.gd`, −10 `produce_takers.gd`, −4 `road_traffic.gd`) |

Kromě 24 odstraněných přímých čtení ze simulace zmizela duplicita 10 příznaků v `Main._save_status()`. Vědomě nebyly zaváděny žádné paralelní `WorldServices` ani globální `after_edit(kind)`.

---

## 5. Prověření mrtvého 3D kódu (A3) a zjednodušené závislosti

| Kandidát A3 | Akce | Důvod a reference |
|---|---|---|
| `ModelLOD.character_levels` (`scripts/view3d/model_lod.gd:98,623,631`) | **Odstraněno** | Write-only pole bez jediného čtenáře v `.gd` (historická data v `work/benchmarks/` zachována). |
| `ViewMode.ANDROID_GPU_MSAA := {}` (`scripts/view3d/view_mode.gd:49`) | **Odstraněno** | Prázdná tabulka a mrtvá smyčka; `android_msaa()` dál vrací `Viewport.MSAA_DISABLED`. |
| `tests/painted_view_checks.gd:86 → experiments/view3d/landscape_cost.gd` | **Přesunuto** | Lokální helpery `_lean_cone_mesh` / `_crop_top` přesunuty do `tests/painted_view_checks.gd`; `experiments/view3d/landscape_cost.gd` zůstal funkční. |
| HLOD v1 (`scripts/view3d/forest_hlod.gd`, `ModelLOD.hlod_style = 0`) | **Ponecháno** | Není mrtvý: aktivně jej používají `tests/painted_view_checks.gd:311–558`, `tools/forest_hlod_probe.gd:145` (`--variants=clump`) a `experiments/view3d/comparison.gd:958` (`hlod*` varianty). Zdokumentováno v komentáři `model_lod.gd:25`; odstranění vyžaduje samostatné rozhodnutí o zrušení v1 varianty v sondě a experimentu. |
| `SurfaceDetails.supported()` (`surface_details.gd:14`) | **Ponecháno** | Aktivní inicializace `world_view.gd:75` + přepínač v experimentech a testech (`comparison.gd`, `painted_view_checks.gd`, `lamp_checks.gd`, `smoke_test.gd`). |
| `WorldView.set_sky` (`world_view.gd:1784`) | **Ponecháno** | Volá `experiments/view3d/boats_gallery.gd:141,211`. |
| `LampLighting` nehybridní větev | **Ponecháno** | Volají `tests/lamp_checks.gd:360–378` a `experiments/lamps/study.gd:38,78`. |
| `GroundShadows` `hybrid_shadows` | **Ponecháno** | Profil `hybrid_shadows` v `experiments/view3d/comparison.gd:738–741` a testy v `tests/painted_view_checks.gd`. |

---

## 6. Benchmark prostorového indexování chodníků (III-A4)

Měřeno stejným deterministickým mikrobenchmarkem mimo repozitář (9 opakování, mediány v µs, Godot 4.7.2 headless):

| Případ | Před (`0949dd7`) | Po (`4a240f9`) | Změna |
|---|---:|---:|---:|
| 45° úhlopříčka, 4 úsečky 40k/50k/60k/4k – `Walkways._segment_cells` | 7 119 µs | 1 229 µs | **5,8× rychlejší** |
| 45° úhlopříčka, 4 úsečky 40k/50k/60k/4k – `CrossingRules._dda_cells` | 1 964 µs | 555 µs | **3,5× rychlejší** |
| Extrémní 45° tah 400k – `Walkways._segment_cells` | 131 311 µs | 3 248 µs | **~40× rychlejší** |
| Extrémní 45° tah 400k – `CrossingRules._dda_cells` | 34 908 µs | 1 553 µs | **~22× rychlejší** |
| 1 000× krátká úsečka 40–160, 0° (walk + crossing) | 1 709 µs | 2 681 µs | +57 % (+0,5 µs / volání) |
| 1 000× krátká úsečka 40–160, 90° | 1 607 µs | 2 628 µs | +64 % (+0,5 µs / volání) |
| 1 000× krátká úsečka 40–160, 45° | 1 942 µs | 3 056 µs | +57 % (+0,6 µs / volání) |
| 1 000× krátká úsečka 40–160, 30° | 1 863 µs | 3 058 µs | +64 % (+0,6 µs / volání) |

- **Ekvivalence:** 3 322 vstupních vektorů × 2 algoritmy = **6 644 posloupností buněk** (osy, přesné rohy, nulová délka, záporné souřadnice, hrany buněk, limity, náhodné tahy) — bitová shoda SHA-256 před vs. po (`D303C06D…F35D90`).
- **Kompromis:** u krátkých úseček přibývá ~0,5 µs na volání kvůli alokaci lokálního `Dictionary` (pro kreslení prstem zanedbatelné; eliminuje kvadratický výbuch u dlouhých úhlopříčných tahů). Různé supercover varianty (`railside_blockers.gd`, `view3d/scenery.gd`, `road_sidewalks.gd`) zůstaly oddělené.

---

## 7. Testy, simulace, rendery a nezávislé review

### Regresní testy a simulace (finální stav na `d29ccc7`)
- **`tests/run.ps1 -Profile Full` (14 sad, 3 workery):** **PASS — 6 106 kontrol, 0 selhání**, 110,07 s (oproti 6 082 kontrolám po Maintenance II: +9 v `world_input`, +5 v `view`, +10 v `play_world`).
  - V průběhu ověřování `Full` narazily sady `building` (~29–42 s) a `world_input` (~18–30 s) na výchozí 30s timeout runneru; po doplnění `building = 90` a `world_input = 60` do `$suiteTimeouts` (`d29ccc7`) prošel celý `Full` na první čistý běh bez jediné chyby.
- **`tools/simulate_building.ps1 -Seeds 731,2026 -Steps 60`:** **PASS — 348 kontrol, 0 selhání**.
- **`tools/simulate_building.ps1 -Replay tests/fixtures/construction/road-middle-join.json`:** **PASS — 9 kontrol, 0 selhání**.
- **Godot `--import` a čistota:** 0 chyb importu, 4 nová unikátní `.uid` metadata (`world_scale.gd.uid`, `boat_wake.gd.uid`, `feature_kinds.gd.uid`, `device_profile.gd.uid`), `git diff --check` čistý, všechny `.gd`/`.md`/`.json` UTF-8 bez BOM.

### Numerické a vizuální ověření III-A1 (2D + 3D s `view.model_lod_enabled = true`)
- Numerické srovnání `BoatWake.wake_hull`, `BoatModels.wake_hull` a konvexní obálky `BoatModels.wake()` proti `0949dd7` napříč 24 kombinacemi (`phase in [0, 1, 2]` × `turn_radius`): **`max_diff = 0.0`**.
- `tests/view_test.gd -- --boats-only` (`view.model_lod_enabled = true`): **64 kontrol, 0 selhání**; vizuálně zkontrolovány skutečné 3D i 2D rendery v `%TEMP%\vlacky-iii-a1-renders\` (`boats-3d-close.png`, `boats-3d-wide.png`, `boats-3d-evening.png`, `boats-3d-winter.png`, `boats-2d-summer.png`, `boats-2d-winter.png`) — loďka, plachta i zakřivená brázda sedí bez artefaktů.

### Nezávislé review (Codex Sol 6.2 Medium, `readOnly: true`, `0949dd7..f533372`)
- **Nálezy:** **0 P1**, **1 P2**, **3 P3** — všechny 4 potvrzeny a opraveny v `377df5e`:
  - **P2 (`tests/play_world_test.gd:2450`):** původní limitní vektor `400000 / sqrt(2)` nedosahoval na stropy `MAX_SEGMENT_CELLS` (8 192) a `MAX_QUERY_CELLS` (4 096) a obsahoval flakující časový check `< 60 ms`. Opraveno odvozením koncových bodů za skutečný strop, ověřením přesné délky `3 * MAX + 2` i skoku na koncovou buňku a odstraněním časového checku z regresní sady.
  - **P3 (`scripts/main.gd:708`):** zpřesněn komentář u `is_pointer_busy()`.
  - **P3 (`scripts/view3d/model_lod.gd:25`):** do komentáře uživatelů HLOD v1 doplněn `experiments/view3d/comparison.gd`.
  - **P3 (`tests/painted_view_checks.gd:86`):** doplněn komentář, že lokální helpery ověřují kontrakty `scenery._two_tone` / `_mesh` nezávisle na `experiments/view3d/landscape_cost.gd`.

---

## 8. Otevřená rizika, odložené body a připravenost na Maintenance III-B

### Otevřená rizika a body k rozhodnutí
1. **HLOD v1 zůstal v produkčním `scripts/view3d/forest_hlod.gd`:** kvůli `tools/forest_hlod_probe.gd` (`--variants=clump`), `experiments/view3d/comparison.gd` a testům v `tests/painted_view_checks.gd`. Pokud uživatel schválí vyřazení historické v1 varianty `clump` ze sondy a testu, lze později odstranit ~125 řádků z `forest_hlod.gd` i větvení `hlod_style`.
2. **Mojibake v textech pro hráče v `scripts/main.gd` (existující i na `main`):** během III-A3 bylo zjištěno rozbité kódování češtiny v chybových hláškách ukládání (`scripts/main.gd:621, 765`) a ve starších komentářích. Záměrně neopravováno v III-A (změna textu pro hráče); doporučeno jako samostatná drobná oprava.
3. **Zbývajících 7 výskytů `["bus_stop", "bus_terminal"]` v `scripts/main.gd`:** mimo přímý rozsah III-A5 (lze snadno převést na `FeatureKinds.BUS_STOPS` v dalším kole).
4. **Neověřeno na reálném zařízení:** Android (Galaxy Tab A7 / Moto G73) ani release export (kde Godot nevyhodnocuje `assert`) nebyly v III-A spouštěny; shoda GPU profilů v `device_profile.gd` je ověřena jednotkovým testem proti původním vzorcům pro 13 názvů GPU.
5. **Testovací cyklus v `tests/`:** starší cyklus `tests/boat_checks.gd:65 ↔ tests/boat_stream_checks.gd:11` zůstal beze změny (mimo produkční `scripts/`).

### Připravenost na Maintenance III-B
- **Připraveno:** po schválení a sloučení `maintenance/iii-a-architecture` do `main` je kódová základna čistá (0 preload cyklů v `scripts/`, sjednocené konstanty a profily GPU, jasné názvy `crossings`, rychlé DDA chodníků, stabilní 14sadový `Full` runner) a připravená na další etapu **Maintenance III-B** (a případné schválené rozdělení větších modulů nebo navazující úklid).
