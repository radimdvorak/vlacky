# Maintenance VI-B2-B (E4) a VI-B2-C: `Landscape._prepare_pending`, `VehicleAtlas` a `RoadCar`

**Stav: zamítnuto, produkční kód nezměněn (stav po VI-B1). Experimentální implementace a přepínače (`B2B`, `K1*`) jsou jen ve větvi `archive/vi-b2-experiments` @ `962b3aa`; příkazy v dokumentu s těmito přepínači fungují jen tam.**

- **Datum:** 2026-12-09
- **Základní revize:** `3946a08` (`maintenance/vi-b2-rendering-optimization`, VI-A + VI-B1)
- **Zdrojová data JSON (PC):** [benchmarks/maintenance-vi-b2-b-pc-2026-12-09.json](benchmarks/maintenance-vi-b2-b-pc-2026-12-09.json)
- **Referenční data VI-A (A7 a PC):** [benchmarks/maintenance-vi-a-a7-2026-12-09.json](benchmarks/maintenance-vi-a-a7-2026-12-09.json), [benchmarks/maintenance-vi-a-pc-2026-12-09.json](benchmarks/maintenance-vi-a-pc-2026-12-09.json)
- **Vizuální kontrola (kontaktní archy mimo repozitář):** `%TEMP%\vlacky-vi-b2-bc\landscape-contact-sheet.png`, `%TEMP%\vlacky-vi-b2-bc\vehicles-contact-sheet.png`

---

## 1. Souhrn rozhodnutí

| Kandidát | Stav | Zdůvodnění |
|---|---|---|
| **VI-B2-B (`Landscape._prepare_pending` + `_draw` / `TerrainChunk._draw`)** | **Zamítnuto uživatelem** (původně navrženo a měřeno jako `B2B`; přínos plynulosti neprokázán, delší první snímek po návratu do 2D, viz [maintenance-vi.md](maintenance-vi.md) kap. 11) | Ve 3D běžela příprava 2D krajiny (`_pending` 1,5 ms/f + `_railside_builder` 2,0 ms/f + jednorázový `_build_clearance_index()` 13,5–21,3 ms na PC) i kresba `TerrainChunk`/`Landscape` při `is_visible_in_tree() == true`. Na PC se práce většinou skryla do 2s warmupu (`201,7 ms`, `75` snímků), ale na Galaxy Tab A7 přetékala do celého 8s okna (`0,40–0,54 ms/f` ve `stress`, `1,71 ms/f` v `gameplay_playground/overview_6`, špička `9,4–11,3 ms`, `175–255 ms` celkem) a při změně sezóny ve 3D spouštěla 2D atlas i na PC (`67+ ms`, `UPDATE_ONCE`). Pozastavení ve 3D s inkrementálním doběhem po návratu do 2D odstraňuje 100 % této zbytečné práce ve 3D bez dlouhého zamrznutí při přepnutí (první snímek po návratu je ale po rozpracované frontě delší, viz kap. 2.2). |
| **VI-B2-C (`VehicleAtlas` a `RoadCar._draw`)** | **Zamítnuto / neimplementováno** | `VehicleAtlas` ve 3D sice dělá zbytečné aktualizace (`3` cache-miss `UPDATE_ONCE` ve `stress` 2–10 s, celkem `0,039–0,040 ms/f` na PC a `0,24–0,26 ms/f` na A7 s `7` špičkami `9–10 ms`), ale v ABBA na PC (`S4`, `map,near,cab,driver`) leží celkový přínos hluboko v meziběhovém šumu (`0,6–12,3 ms` rozptyl vs `0,04 ms/f` cena; `near −3,24 ms` šum, `cab −1,17 ms` šum, `driver +1,55 ms`). Podle pravidla úkolu kandidáta neimplementujeme a uzavíráme. |

---

## 2. VI-B2-B (E4): Analýza příčiny `Landscape._prepare_pending`

### 2.1 Co se ve 3D připravuje a proč
- `Landscape._ready()` ([scripts/landscape.gd:77](../scripts/landscape.gd#L77)) připojuje `RenderingServer.frame_post_draw.connect(_prepare_pending)`.
- `ViewMode.set_mode()` ([scripts/view3d/view_mode.gd:334](../scripts/view3d/view_mode.gd#L334)) přepíná do 3D pouze nastavením `get_viewport().canvas_cull_mask = OVERLAY_BIT`; `Landscape.is_visible_in_tree()` proto zůstává `true`.
- `_prepare_pending()` ([scripts/landscape.gd:442-475](../scripts/landscape.gd#L442-L475)) kontrolovalo pouze `is_visible_in_tree()`, takže po vstupu do 3D dál vykonávalo:
  1. `_railside_builder.run(RAILSIDE_USEC)` (`2 000 µs/f`, po dokončení `_finish_railside()` + `queue_redraw()`),
  2. smyčku přes `_pending` (`PREPARE_USEC = 1 500 µs/f`) volající `_decorations(cell, kind)` → `decoration_clear()`, která při `_index_dirty == true` spouští `_build_clearance_index()` (`13,5–21,3 ms` špička na 1. snímku na PC),
  3. `_chunks[chosen][1].queue_redraw()` → zbytečné `TerrainChunk._draw()` ve 3D (`233×` při studeném startu na PC, `135–161×` na A7).
- Navíc `Landscape._draw()` ([scripts/landscape.gd:379](../scripts/landscape.gd#L379)) nemělo O1 guard, takže při změně ročního období ve 3D (z horní lišty přes `Main._apply_environment()` [scripts/main.gd:4046](../scripts/main.gd#L4046)) překreslilo 2D krajinu, spustilo `_atlas.render_target_update_mode = SubViewport.UPDATE_ONCE` (1280×960 2D atlas) a nastartovalo nový `_railside_builder`.

### 2.2 Závislost 3D rendereru a vliv na návrat do 2D
- **Potřebuje 3D renderer data `Landscape`?** **Ne.** `WorldView` a `Scenery` ([scripts/view3d/scenery.gd:56,852](../scripts/view3d/scenery.gd#L56)) čtou výhradně `WorldState.Geometry` (`read_geometry()`) a vlastní si vlastní `_chunk_cache` a `_railside_cache` / `RailsideBuilder.for_geometry()`. Jediný simulační volající na `world._landscape` je `FigureWalks` přes `landscape.near_rail()` ([scripts/figure_walks.gd:402](../scripts/figure_walks.gd#L402)), které si `_clearance_index` sestavuje nezávisle na `_pending`, `_decor_cache` i `_railside_builder`.
- **Dočasná vs trvalá práce a rozdíl PC vs A7:** Jde o **dočasnou práci po změně/načtení světa** (v klidu při prázdném `_pending` a `_railside_builder == null` stojí jen kontrola `~2,7–3,8 µs/f` na PC, `~13 µs/f` na A7 v `boat_streams/stern_bridge`). Poznámka: pokud po posunu 2D kamery zůstanou v `_pending` souřadnice mimo `_wanted`, `not _pending.is_empty()` zůstane `true`, ale smyčka skončí v 1. iteraci (`best == INF`).
  - Protože rozpočty `PREPARE_USEC = 1 500 µs` a `RAILSIDE_USEC = 2 000 µs` jsou fixní na snímek, **rychlejší PC** stihne za jeden snímek ~3–4× více buněk/kroků a v `comparison.gd` vyprázdní frontu ještě během 2s warmupu (`75` snímků ≈ `0,5–0,8 s`). **Galaxy Tab A7** při `14–30 FPS` během 2 s stihne jen `~27–55` snímků s menším počtem buněk na řez, takže v `maintenance-vi-a-a7-2026-12-09.json` přeteklo do měřeného 8s okna ještě **`175–255 ms`** práce (`0,40–0,54 ms/f` ve `stress`, **`1,71 ms/f`** v `gameplay_playground/overview_6`), `135–161` kreslení `TerrainChunk` (`52–200 µs/f`) a špičky **`9,4–11,3 ms`**.
- **Návrat do 2D bez zamrznutí:** Při pozastavení ve 3D a obnovení přes `redraw_after_cull()` + `frame_post_draw` pokračují `_pending` i `_railside_builder` po návratu do 2D v identických rozpočtech `1,5 ms + 2,0 ms` na snímek. Nenastává dlouhé zamrznutí (doběh běží v rozpočtu po řezech), ale **první snímek po návratu do 2D je delší**, pokud byla fronta při odchodu z 2D nebo během 3D rozpracovaná: PC studený restore 21,2 → 44,1 ms, změna sezóny 20,8 → 37,0 ms, Undo 12,3 → 24,4 ms (JSON `maintenance-vi-b2-b-pc-2026-12-09.json`), doběh trvá 8–29 snímků. Je to tedy částečný přesun práce z 3D do návratu (v běžném klidném přepnutí s prázdnou frontou se neprojeví); na A7 nezměřeno.

### 2.3 Mapa spouštěčů plnících frontu (`_pending` / `_railside_builder`)

| Spouštěč | Místo v kódu | Co naplní | Naměřeno ve 3D na PC bez B2B |
|---|---|---|---|
| **Načtení světa / cold start** | `WorldStore.restore` + `invalidate_clearance` + `queue_redraw` | `_pending` (všechny viditelné chunky), `_railside_builder`, `_index_dirty` | **75 snímků**, **201,7 ms** (`140,9 ms` `_pending` + `60,0 ms` railside + `13,5 ms` index spike), **233** `TerrainChunk._draw` |
| **Stavění / mazání** | `invalidate_clearance()` ([landscape.gd:80](../scripts/landscape.gd#L80)), `invalidate_road_preview()` (`:101`) | dotčené chunky v `_pending`, `_railside_dirty = true` | **13 snímků**, **21,2 ms**, **49** `TerrainChunk._draw` (`invalidate_clearance`); **4 snímky / 15,1 ms** (`paint_segment`) |
| **Undo / Redo krajiny** | `Main._undo_last_track` / `_redo_last_action` / `HistoryState.apply` → `cells = ...` ([landscape.gd:31](../scripts/landscape.gd#L31)) | `_decor_cache.clear()`, `_redraw_chunks()` → `_pending` pro všechny chunky | **>60 snímků**, **>104 ms**, **201–208** `TerrainChunk._draw` (`702` buněk za 60 snímků) |
| **Změna sezóny ve 3D** | `Main._apply_environment` (`main.gd:4046`) → `_landscape.queue_redraw()` | `_atlas` `UPDATE_ONCE` (1280×960) + `_start_railside()` | **1× atlas**, **>30 snímků**, **>66,9 ms** `_railside_builder` |
| **Reset / nový svět** | `Main._reset_world` (`main.gd:5141`) | nejprve přepne do `MAP`, `HistoryState.apply` vyčistí a naplní nové `_pending` | běží ve 2D (`60+` snímků, `95,4 ms`) |

### 2.4 Implementace B2-B
- `scripts/railside.gd`: přidány statické přepínače a čítače v `RefCounted` skriptu (`skip_culled_preparation := true`, `skipped_preparations`, `prepared_passes`, `skipped_draws`, `drawn`), aby `Node` skript nedržel statický graf při ukončení.
- `scripts/landscape.gd`:
  - `CULLED_DRAWS := "landscape_culled_draws"` + `redraw_after_cull()` na `Landscape` i `TerrainChunk`,
  - `_prepare_pending()` (`:442-450`): při `Railside.skip_culled_preparation and get_viewport().canvas_cull_mask & visibility_layer == 0` okamžitě vrací (a inkrementuje `skipped_preparations`, pokud zbývá práce),
  - `_draw()` (`:381-385`) a `_draw_chunk()` (`:492-496`): při ořezu se přidají do skupiny `CULLED_DRAWS` a vrátí se.
- `scripts/landscape_art.gd`: ochrana `if _palette.is_empty(): return` v `_draw()` (`:19`), pokud `Landscape._draw()` bylo ve 3D ořezáno před prvním nastavením palety (odhaleno sadou `view`).
- `scripts/view3d/view_mode.gd`: v `set_mode(MAP)` přidáno `get_tree().call_group("landscape_culled_draws", "redraw_after_cull")` ([view_mode.gd:343](../scripts/view3d/view_mode.gd#L343)).
- Benchmarkové přepínače (`B2B`): `experiments/view3d/perf_fixes.gd`, `experiments/view3d/scenario_activity.gd`, `tools/perf-fixes.ps1`, `tools/experiment-3d.ps1`, `tools/experiment-3d-android.ps1`.

---

## 3. Měření B2-B na PC (RTX 4060, 1280×720, `-Uncapped`)

### 3.1 Přímý A/B test spouštěčů (`b2b_ab_cold.gd`: vstup do 3D → 60 snímků → návrat do 2D)

| Scénář | Arm | Ve 3D: připravených buněk / průchodů / kreseb | Ve 3D: přeskočeno (prep / draw) | Návrat 3D→2D `set_mode` / `1. snímek` | Doběh ve 2D (`drain_frames` / `prepare_max`) |
|---|---|---:|---:|---:|---:|
| **Studený `restore`** | A (`B2B off`) | `744` / `24` / `185` (`max 3,94 ms`) | `0` / `0` | `2,99` / `21,20 ms` | `1` snímek / `0,00 ms` |
| **Studený `restore`** | **B (`B2B on`)** | **`0` / `0` / `0`** (`0,00 ms`) | **`61` / `22`** | `3,00` / `44,14 ms` | **`25` snímků / `4,23 ms`** (plynulé) |
| **Zima + Vánoce ve 3D** | A (`B2B off`) | `_art="winter"`, `8` railside / `2` | `0` / `0` | `3,26` / `20,77 ms` | `1` snímek / `0,00 ms` |
| **Zima + Vánoce ve 3D** | **B (`B2B on`)** | `_art="summer"`, **`0` / `0` / `0`** | `0` / **`1`** | `3,21` / `37,03 ms` | **`8` snímků / `0,00 ms`** (`_art="winter"`) |
| **Undo krajiny → 3D** | A (`B2B off`) | `744` / `23` / `203` (`worst 23,39 ms`) | `0` / `0` | `2,98` / `12,26 ms` | `1` snímek / `0,00 ms` |
| **Undo krajiny → 3D** | **B (`B2B on`)** | **`0` / `0` / `0`** (`worst 13,69 ms`) | **`61` / `122`** | `3,57` / `24,39 ms` | **`29` snímků / `1,70 ms`** |

### 3.2 Scénář S4 ABBA (`-FrameGuard off`, `A = O1+O2+B1A+B1B+B1C+B1D`, `B = +B2B`) a produkce (`-FrameGuard on`)

Na ustáleném PC se `_pending` po 2s warmupu vyprázdní už před měřeným oknem (s výjimkou sirotčích souřadnic mimo `_wanted` v `parking` `563` / `463` a `driver_fog` `1 606` / `1 593` přeskočených kontrol v B), takže rozdíly v S4 jsou v běžném rozptylu PC (`0,12–10,8 ms` spread):

| Pohled | P50 A → B (Δ) [ms] | P95 A → B (Δ) [ms] | P99 A → B (Δ) [ms] | `main` A → B [ms] | `FrameGuard on` P50 / P95 / `main` |
|---|---:|---:|---:|---:|---:|
| `map` (2D) | 23,79 → 24,45 (+0,66)† | 26,26 → 27,67 (+1,41)† | 27,79 → 30,63 (+2,84) | 19,43 → 20,23 | 25,91 / 31,78 / 21,57 |
| `parking` (3D) | 15,92 → 16,24 (+0,32)† | 22,72 → 23,28 (+0,56)† | 25,95 → 27,00 (+1,05)† | 12,86 → 13,12 | 17,49 / 23,28 / 13,23 |
| `depot` (3D) | 17,36 → 14,61 (−2,75)† | 26,80 → 20,92 (−5,88)† | 34,93 → 22,86 (−12,07)† | 15,21 → 12,04 | 13,89 / 21,11 / 11,33 |
| `near` (3D) | 17,06 → 14,26 (−2,80)† | 24,41 → 20,09 (−4,32) | 26,67 → 22,04 (−4,64)† | 14,30 → 11,59 | 14,12 / 19,23 / 11,25 |
| `cab` (3D) | 14,50 → 15,25 (+0,75) | 22,01 → 21,34 (−0,67)† | 23,33 → 23,14 (−0,19)† | 11,90 → 12,95 | 15,01 / 22,09 / 12,94 |
| `driver` (3D) | 14,05 → 14,17 (+0,11)† | 19,81 → 20,17 (+0,36)† | 21,62 → 21,90 (+0,28)† | 11,46 → 11,85 | 14,37 / 21,19 / 11,71 |
| `crowd` (3D) | 14,11 → 14,49 (+0,38) | 19,10 → 20,20 (+1,10)† | 20,77 → 21,73 (+0,96)† | 11,40 → 11,67 | 18,43 / 23,81 / 14,85 |
| `crowd_2d` (2D) | 21,56 → 21,65 (+0,09)† | 26,04 → 26,85 (+0,81)† | 29,13 → 29,32 (+0,19)† | 19,20 → 19,34 | 22,81 / 26,25 / 19,78 |
| `driver_fog` (3D) | 11,21 → 11,10 (−0,11)† | 19,60 → 20,24 (+0,64)† | 21,99 → 21,93 (−0,06)† | 10,10 → 10,10 | 11,56 / 18,79 / 10,16 |
| `plots_overview` | 14,02 → 14,58 (+0,55)† | 18,20 → 20,67 (+2,47)† | 19,29 → 21,97 (+2,67)† | 11,07 → 12,21 | 14,37 / 19,25 / 11,86 |
| `boats_overview` | 14,15 → 15,84 (+1,69)† | 20,27 → 19,10 (−1,17)† | 22,17 → 21,04 (−1,13)† | 11,47 → 12,01 | 14,61 / 16,26 / 10,91 |

† rozdíl nepřesahuje meziběhové rozpětí (v šumu). Všechny pohledy splňují PC limit P95 ≤ 33,3 ms; v `FrameGuard on` zůstalo rozlišení stabilně `[1280, 720]`.

- **`SwitchDiag` (`stress`, A vs B):** teplý přechod `3D→2D` `set_mode` `3,38–3,50 ms` (A) vs `3,60–4,26 ms` (B); studený vstup `369,6` vs `448,8 ms` (běžný rozptyl).
- **`Post3dDiag` (`stress`, A vs B):** paměť po návratu do 2D `102,94 MB` (A) vs `103,02 MB` (B), `map_after_3d` P95 `12,63 ms` vs `13,39 ms`.

---

## 4. VI-B2-C (`VehicleAtlas` a `RoadCar`): Analýza a důvod zamítnutí

### 4.1 Ověření chování ve 3D
- `VehicleAtlas` ([scripts/vehicle_atlas.gd:18,27-97](../scripts/vehicle_atlas.gd#L18)) má jen dva volající: `RoadCar._draw()` ([road_car.gd:269](../scripts/road_car.gd#L269)) a `Train.Car._draw()` ([train.gd:740](../scripts/train.gd#L740)). **3D renderer `VehicleAtlas` vůbec nečte** (používá vlastní 3D modely).
- Ve 3D dochází k těmto zbytečným aktualizacím:
  - **PC (`stress` 2–10 s ve 3D, živý provoz):** `138×` `RoadCar._draw` (`14,0 µs/f`), `3×` `paint_miss` → `UPDATE_ONCE` + `Sheet._draw` (`13,5 µs/f`, špička `2,85 ms`), `573×` `_finish_pages` (`11,5 µs/f`, z toho `3×` s prací) → celkem **`39,0 µs/f` (`0,039 ms/f`)**. V `S4` (večer) **`40,4 µs/f` (`0,040 ms/f`)**. Při přepnutí večera přímo ve 3D: `13` cache-missů (`Sheet` špička `4,99 ms`) a `125` kreseb (`21,6 ms`).
  - **Galaxy Tab A7 (`stress/near` z `maintenance-vi-a-a7-2026-12-09.json`):** `293×` `RoadCar._draw` (`95,6 µs/f`), `7×` `Sheet._draw` (`122,0 µs/f`, špička **`9,06–10,31 ms`**), `444×` `_finish_pages` (`34,5 µs/f`) → celkem **`252 µs/f` (`0,252 ms/f`)**.
- Případné O1 potlačení by po návratu do 2D nezpůsobilo zastaralý obsah (`redraw_after_cull()` překreslí a `VehicleAtlas.paint()` při missu okamžitě vykreslí vektorovou náhradu).

### 4.2 Zkušební ABBA na PC (`S4`, `map,near,cab,driver`, `-FrameGuard off`) → ZAMÍTNUTO
Zkušební porovnání `A = O1+O2+B1A+B1B+B1C+B1D+B2B` vs `B = +B2C` (`RoadCar._draw` O1 + `VehicleAtlas._dirty`) ukázalo na PC rozdíly zcela pohlcené rozptylem měření:

| Pohled | P50 A → B (Δ) [ms] | P95 A → B (Δ) [ms] | `main` A → B (Δ) [ms] | Rozptyl (spread) |
|---|---:|---:|---:|---:|
| `map` (2D) | 26,16 → 23,15 (−3,01) | 31,95 → 27,45 (−4,50) | 21,20 → 19,34 (−1,86) | `1,00–2,60 ms` |
| `near` (3D) | 15,89 → 13,99 (−1,90)† | 23,76 → 18,70 (−5,06) | 14,52 → 11,28 (−3,24)† | `2,11–7,45 ms` |
| `cab` (3D) | 13,80 → 16,30 (+2,49)† | 25,72 → 18,92 (−6,80)† | 13,40 → 12,23 (−1,17)† | `1,90–12,27 ms` |
| `driver` (3D) | 14,57 → 16,95 (+2,38) | 20,33 → 21,93 (+1,60)† | 11,98 → 13,53 (+1,55) | `0,61–5,37 ms` |

Vlastní cena `0,04 ms/f` na PC (a `0,25 ms/f` na A7) je 15–300× menší než meziběhový šum (`near` kleslo, `driver` stouplo o `+1,55 ms`). Dočasné úpravy `B2C` byly kompletně vráceny a kandidát je uzavřen bez implementace.

---

## 5. Vizuální kontrola a ověření

- **Deterministická vizuální kontrola (`%TEMP%\vlacky-vi-b2-bc\landscape-contact-sheet.png`, `vehicles-contact-sheet.png`):**
  - Krajina (`load`, `season_winter` + Vánoce přepnuté ve 3D, `build`, `undo_redo`) po návratu do 2D v B (`B2B on`) je ve všech 4 scénách **pixelově shodná** s referencí, která nikdy neopustila 2D (`ref_vs_b_changed = 0`, `ref_vs_b_max = 0`).
  - Vozidla (`car`, `bus`, `loco`, `wagon`, brzdová světla, blinkry, večer) po návratu do 2D bezchybně vykreslena (`vehicles_day` A vs B `0` změněných pixelů).
- **Testy:** nové kontroly v [tests/cull_render_checks.gd](../tests/cull_render_checks.gd) (`_landscape`) a [tests/character_lod_checks.gd](../tests/character_lod_checks.gd) (`B2B`); spuštěna sada `Full` přes `tests/run.ps1 -Profile Full`.

---

## 6. Příkazy pro PC a Android (pro navazující měření na zařízení)

### PC (hotovo)

```powershell
# S4 ABBA pro B2B (-FrameGuard off, -Uncapped):
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S4 -PerfFixes "O1+O2+B1A+B1B+B1C+B1D" -FrameGuard off -Uncapped -TimeoutSeconds 600
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S4 -PerfFixes "O1+O2+B1A+B1B+B1C+B1D+B2B" -FrameGuard off -Uncapped -TimeoutSeconds 600
# Produkční konfigurace s FrameGuard on:
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S4 -Uncapped -TimeoutSeconds 600
```

### Android – Moto G73 5G (USB `ZY22HCGNVX`) a Galaxy Tab A7 (`R9TR30LB53J`) — **nespouštěno**

```powershell
$adb = 'C:\Users\drad\AppData\Local\Android\Sdk\platform-tools\adb.exe'
& $adb devices

# Moto G73 5G (USB) – první běh sestaví a nainstaluje APK, další běhy použijí -ReuseInstalled:
$dev = 'ZY22HCGNVX'
.\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled `
    -Fixture stress -Scenario S4 -PerfFixes "O1+O2+B1A+B1B+B1C+B1D+B2B" -FrameGuard off -TimeoutSeconds 900
$apk = '<cesta z Reusable APK>'
.\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $apk -ReuseInstalled `
    -Fixture stress -Scenario S4 -PerfFixes "O1+O2+B1A+B1B+B1C+B1D" -FrameGuard off -TimeoutSeconds 900
.\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $apk -ReuseInstalled `
    -Fixture stress -Scenario S4 -FrameGuard on -TimeoutSeconds 900

# Galaxy Tab A7 (USB, bez připojení v tomto kroku) – redukované pohledy pro rychlé A/B včetně gameplay_playground:
$a7 = 'R9TR30LB53J'
.\tools\experiment-3d-android.ps1 -Device $a7 -KeepInstalled -Apk $apk `
    -Fixture stress -Profile gameplay_playground -PerfFixes "O1+O2+B1A+B1B+B1C+B1D+B2B" -FrameGuard off -TimeoutSeconds 600
.\tools\experiment-3d-android.ps1 -Device $a7 -KeepInstalled -Apk $apk -ReuseInstalled `
    -Fixture stress -Profile gameplay_playground -PerfFixes "O1+O2+B1A+B1B+B1C+B1D" -FrameGuard off -TimeoutSeconds 600
```

---

## 7. Otevřená rizika a neověřené body

- **Android (Moto G73 i Galaxy Tab A7):** v tomto úkolu nebylo spuštěno (na pokyn vedoucího); reálný dopad `B2B` na P95 a odstranění `9,4–11,3 ms` špiček `_build_clearance_index()` na A7 je potřeba potvrdit přímo na zařízeních.
- **Sirotčí souřadnice v `Landscape._pending` mimo `_wanted`:** pokud se 2D kamera posune dřív, než se okrajový chunk dokončí, zůstane záznam v `_pending` až do přesažení 96 chunků nebo návratu kamery (ve 3D je s `B2B` přeskočen okamžitě; ve 2D pak dělá jednu `best == INF` iteraci za snímek).
- **Kombinace s B2A (kouř):** současná práce VI-B2-A také upravuje `perf_fixes.gd`, `perf-fixes.ps1`, `experiment-3d*.ps1` a `view_mode.gd`; při slučování je potřeba spojit `B2A` a `B2B` v `ValidatePattern` a `$order`.
