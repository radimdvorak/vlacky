# Maintenance VI-A (A4+A5): Audit 2D/3D režie, diagnostika a referenční měření na PC

- **Datum:** 2026-12-09
- **Výchozí revize:** `174523c` (`0.32.0`)
- **Commit diagnostického harnessu (nástroje):** `cbd4379`
- **Dočasný diagnostický commit (sondy v herních skriptech, `DO NOT MERGE`):** `53898ca`
- **JSON výstup:** [benchmarks/maintenance-vi-a-pc-2026-12-09.json](benchmarks/maintenance-vi-a-pc-2026-12-09.json)

> [!IMPORTANT]
> Veškerá naměřená čísla v tomto dokumentu pocházejí z **PC** (`Inspiron 16 Plus 7630`, `NVIDIA GeForce RTX 4060 Laptop GPU`, `Windows`, `gl_compatibility/OpenGL ES 3.3.0`). **Mobilní zařízení (Galaxy Tab A7, Moto G73) zatím NEBYLA měřena** — v oddílu 5 jsou pouze připravené PowerShell příkazy pro navazující fázi.

---

## 1. Inventura existující diagnostiky, zkreslení a seznam mezer

Statickým průzkumem repozitáře na výchozím commitu `174523c` bylo ověřeno **42** implementací `_draw()` a **31** implementací `_process()` v `scripts/`; `_physics_process()` se nevyskytuje ani jednou (**0** výskytů).

### Co existující sondy a census měřily před A4+A5

| Nástroj / proměnná | Co měří | Omezení na `174523c` |
|---|---|---|
| `experiments/view3d/comparison.gd` (`BENCH_3D`) | `avg_ms`, `p95_ms`, `p99_ms`, `max_ms`, `main_update_ms`, `render_phase_ms`, `draw_calls`, `primitives`, `video_mem_mb`, `car_distance`, `train_distance` | Profil `gameplay` vynechával `p50_ms` (to bylo jen v `mesh_stats` pro `PeopleOnly`) a nevypisoval nejpomalejší snímky v kombinaci s `gameplay`; chyběl přepínač pro zařazení `crowd` a `crowd_2d` do `-Gameplay`. |
| `experiments/view3d/hitch_recorder.gd` (`BENCH_HITCH`) | Histogram snímků nad prahy (např. `>33,3 ms`, `>40 ms`, `>50 ms`, `>100 ms`), nejhorší snímky | `gameplay` sice nahrával snímky, ale nevypisoval strukturovaný rozpad `hitch_stats` a `slowest_frames` do výsledků mimo zkrácený souhrn. |
| `experiments/view3d/comparison.gd` (`BENCH_3D_WINDOW`) | Okna po 5 s (nejhorší okno v pohledu) | OK pro makroskopické hledání špiček; neměří příčinu po skriptech. |
| `scripts/cpu_probe.gd` (`BENCH_3D_CPU`) | Subsystémové úseky (`traffic.*`, `train.process`, `view.sync`, `view.*`, `state.*`, `cargo.draw_character`) | Měřil výhradně **inclusive** čas bez hlídače zanoření, takže vnořená volání (např. `traffic.process` vs `traffic.advance` vs `traffic.grid_index`, nebo `view.sync` vs `view.payloads` vs `state.read_payloads`) se nedala bezpečně sčítat bez ručního odečítání. Neměl žádný hrubý spínač oddělující levné produkční sondy od jemných per-skript sond (`detail_enabled`). |
| `_start_draw_census()` (`BENCH_2D_DRAWS`) | Počet `CanvasItem.draw` signálů seskupený podle `node.get_script().resource_path.get_file()` | **Neřešil čas (usec)** — počet překreslení není důkaz CPU ceny (`weather.gd#Mist` např. dělá 1 616 překreslení za 20 s při ceně jen 2,8 µs/snímek díky brzkému návratu). Navíc mylně označoval všechny bezskriptové potomky `Node2D` jako `"Node2D"` (ve skutečnosti zejména `train.gd#_wait_indicator`) a vnořené GDScript třídy jako `""` (`train.gd#Car`, `weather.gd#Mist` apod.). |
| `queue_redraw()` | Nijak neměřeno | Nebyla k dispozici žádná evidence počtu volání `queue_redraw()` proti skutečně vykonaným `_draw()`. |
| Přepnutí 2D ↔ 3D | Pouze studený `build_ms` v `BENCH_3D_PREP` (`tablet_entry.gd` / `comparison.gd`) | Chybělo systematické měření studeného i teplého přepnutí `2D → 3D` a `3D → 2D` včetně doby do prvního vykresleného snímku (`set_mode_ms` + `first_frame_ms`) při běžící simulaci. |
| `Viewport` CPU/GPU split | Pouze jednorázové profilery v `tools/performance_scene.gd` | V `comparison.gd` nebylo zapínáno `RenderingServer.viewport_set_measure_render_time`, takže `render_phase_ms` nebylo rozděleno na `viewport_cpu_ms`, `viewport_gpu_ms` a `frame_setup_ms`. |

### Zjištěné mezery a jak byly v A4+A5 vyřešeny

1. **Rozdělení `2D _draw()` vs `_process()` po skriptech (inclusive vs exclusive):**
   - *Návrh:* Přidat do `CpuProbe` příznak `detail_enabled` a zásobník aktivních rámců (`_push`/`_pop`) s `d_begin`/`d_end` a `q_count`, které při vypnutí končí jediným `if not enabled or not detail_enabled: return`.
   - *Stav:* Realizováno v `cbd4379` (`scripts/cpu_probe.gd`) + dočasně osazeno do 41 skriptů v `53898ca` (`DO NOT MERGE`).
2. **Nejednoznacznost `"Node2D"` a `""` v `BENCH_2D_DRAWS`:**
   - *Návrh:* Rozlišit v `_node_draw_key()` bezskriptové potomky jménem nejbližšího předka se skriptem (`<parent_script>#Node2D`) a bezcestné vnořené třídy (`get_script().get_global_name()` / `<parent_script>#inner`).
   - *Stav:* Realizováno v `cbd4379` (`experiments/view3d/comparison.gd`). Původních `400–630` překreslení „`Node2D` bez skriptu“ se tak přesně identifikovalo jako `train.gd#Node2D` (kruhový indikátor čekání vlaku `_wait_indicator`).
3. **Počet `queue_redraw()` (`BENCH_2D_QUEUES`):**
   - *Návrh:* Počítadlo `Probe.q_count(key)` před `queue_redraw()` v skriptech.
   - *Stav:* Realizováno v `cbd4379` + `53898ca`.
4. **Hladké metriky (`p50_ms`, `hitch_stats`, `slowest_frames`) + `crowd`/`crowd_2d` v `-Gameplay`:**
   - *Návrh:* Přidat `-IncludeCrowd` do `gameplay`, reportovat `p50_ms`, `hitch_stats` a `slowest_frames` (mimo kompaktní řádek `BENCH_3D` pro Android logcat limit < 950 B).
   - *Stav:* Realizováno v `cbd4379`.
5. **Měření latence přepnutí 2D ↔ 3D (`-SwitchDiag` / `BENCH_3D_SWITCH`):**
   - *Návrh:* Oddělená sekvence po hlavním benchmarku na živé nezastavené simulaci: 1× studený přechod `2D → 3D` a 3× teplý cyklus `2D → 3D` + `3D → 2D`.
   - *Stav:* Realizováno v `cbd4379`.
6. **Statická mezera bez dopadu na `regular`/`stress` (pouliční lampy):**
   - `LampLighting._process` (`scripts/view3d/lamp_lighting.gd:134`) a `StaticLampLight._process` (`scripts/view3d/static_lamp_light.gd:341`) nemají rychlý `return` pro 2D režim `MAP`. Ve fixture `regular` a `stress` je 0 lamp, takže se v tomto měření neprojevily; ve světech s lampami jde o kandidáta ke kontrole.

### Zkreslení instrumentací (proč oddělujeme běhy)

Jak ukázalo srovnání na `stress` (sekce 3 níže), zapnutí `Probe.detail_enabled` + GPU timestampů (`-ScriptDiag`) přidává při ~141–169 voláních sond na snímek přibližně **+0,4 až +1,8 ms** do `main_update_ms` (a v pohledech s hustými postavami/dopravou zvedá `P95` ze `13,6–13,9 ms` až na `19,0–19,3 ms`). Proto platí striktní oddělení:
- **Plynulost (`smoothness`)** měříme vždy bez `Probe.detail_enabled`, bez `draw_census` a bez GPU timestampů (čistý kód na `cbd4379`).
- **Diagnostiku (`diagnostics`)** měříme v samostatném běhu (`-ScriptDiag` na `53898ca`) výhradně pro rozklad času po kategoriích a skriptech.

---

## 2. Doplněná diagnostika a zamezení dvojího započítání

Rozdělení do dvou oddělených commitů nad `174523c`:
1. **`cbd4379` — `diag(bench): add gameplay smoothness metrics, script-diag gate and 2D/3D switch timing`**
   - Upraveno: `scripts/cpu_probe.gd`, `experiments/view3d/comparison.gd`, `experiments/view3d/benchmark.gd`, `experiments/view3d/tablet_entry.gd`, `tools/experiment-3d.ps1`, `tools/experiment-3d-android.ps1`.
   - Přidané přepínače: `BENCH_SCRIPT_DIAG=1` / `-ScriptDiag`, `-SwitchDiag`, `-Gameplay`, `-IncludeCrowd`, `-MeasureSeconds` (PC).
   - **Sdílený zásobník času v `CpuProbe` (`_push`/`_pop`):** jak `Probe.begin`/`end`, tak `Probe.d_begin`/`d_end` používají jediný LIFO zásobník aktivních rámců. Při návratu vnitřního rámce se jeho `elapsed` přičte do `children_us` rodiče, takže `exclusive_us = elapsed - children_us` nikdy nezapočítá vnořené volání dvakrát (např. `draw:cargo.gd` vs `cargo.draw_character`, nebo `traffic.process` vs `traffic.advance`).
2. **`53898ca` — `diag(perf): temporary per-script _draw/_process/queue_redraw probes (DO NOT MERGE)`**
   - Obsahuje výhradně per-skript počítadla (`Probe.d_begin`/`d_end`/`q_count`) ve **41 souborech** v `scripts/` (včetně základní třídy `rail_feature.gd`, ze které dědí `bus_stop`, `bus_terminal`, `depot`, `fuel_station`, `lamp`, `parking_lot`, `pier`, `garden`, `playground`, `rock_cluster`, `snowman`). Tento commit **nesmí do `main`**.

---

## 3. Referenční měření na PC

### Metodika a kontrola prostředí
- **Konfigurace:** produkční `RenderOptions` (`gameplay`, `model_lod_enabled=true`, `frame_guard=true`, `perf_fixes=O1+O2`), `Uncapped` (VSync vypnut), rozlišení `1280×720`, simulace živě běžící (8 s na pohled, `driver_fog` 20 s).
- **Opakování:** 3× střídavě (`regular` / `stress`) pro plynulost na `cbd4379`; 2× střídavě s `-ScriptDiag` (`diag_on`) + 1× `diag_off` na `53898ca`.
- **Zátěž CPU na PC:** kontrolována před a po každém běhu (plynulost: před `1–17 %`, po `0–24 %`; diagnostika: před `2–14 %`, po `4–23 %`). Nebyly spuštěny žádné jiné těžké procesy.
- **Ověření pohybu vozidel (minimální ujetá vzdálenost napříč 3 běhy):**
  - `regular`: auta `>= 2 912,4` (8s pohledy `3 242–3 673`, `driver_fog` `9 341,0`), vlaky `>= 1 549,7` (`driver_fog` `1 669,1`).
  - `stress`: auta `>= 11 619,8` (8s pohledy `11 620–13 195`, `driver_fog` `29 810,4`), vlaky `>= 2 753,6`.

### 3A. Plynulost a rozptyl (`cbd4379`, medián 3 běhů, v závorce rozptyl `[min–max]`, limit PC P95 ≤ 33,3 ms)

#### Svět `regular`

| Pohled | Typ | Snímků celkem | P50 [min–max] (ms) | P95 [min–max] (ms) | P99 [min–max] (ms) | Průměr (ms) | Max (ms) | Hitche (>33,3 / >40 / >50 / >100 ms) | `main` (ms) | `render` (ms) | Draw calls / Primitiva | VRAM (MB) |
|---|---|---:|---|---|---|---|---:|---|---:|---:|---:|---:|
| `map` | 2D | 4 726 | **5,47** [4,26–5,60] | **6,93** [5,13–7,02] | 7,81 [5,53–8,14] | 5,61 | 18,21 | 0 / 0 / 0 / 0 | 2,68 | 2,81 | 538 / 109 581 | 70,5 |
| `crowd_2d` | 2D | 5 452 | **4,02** [3,62–4,23] | **4,80** [4,34–5,37] | 6,83 [6,00–7,36] | 4,24 | 525,91 | 5 / 5 / 5 / 5 | 2,48 | 1,70 | 205 / 42 639 | 89,4 |
| `near` | 3D | 3 905 | **5,92** [4,92–6,87] | **6,77** [5,57–10,88] | 7,95 [5,86–16,09] | 6,38 | 512,78 | 2 / 2 / 2 / 2 | 3,78 | 2,50 | 570 / 431 864 | 117,6 |
| `cab` | 3D | 4 204 | **5,72** [4,64–5,87] | **7,05** [5,32–7,16] | 9,37 [5,81–11,21] | 5,89 | 527,67 | 3 / 3 / 2 / 2 | 3,90 | 1,89 | 219 / 272 515 | 117,7 |
| `driver` | 3D | 3 924 | **6,08** [5,04–6,12] | **7,05** [5,72–7,10] | 8,01 [6,32–8,23] | 6,59 | 520,73 | 3 / 3 / 3 / 3 | 3,94 | 2,51 | 351 / 355 574 | 117,7 |
| `crowd` | 3D | 3 758 | **6,21** [5,46–6,28] | **7,04** [6,36–7,08] | 8,20 [8,03–9,25] | 6,36 | 516,98 | 3 / 3 / 3 / 3 | 4,07 | 2,44 | 377 / 419 225 | 118,2 |
| `parking` | 3D | 4 198 | **6,01** [4,71–6,02] | **6,87** [5,76–7,13] | 7,92 [6,53–7,96] | 5,99 | 523,37 | 2 / 2 / 2 / 2 | 3,90 | 1,97 | 451 / 542 899 | 99,3 |
| `depot` | 3D | 3 990 | **5,99** [4,72–6,37] | **6,96** [6,04–8,40] | 7,55 [6,93–9,17] | 6,83 | 518,07 | 3 / 3 / 3 / 3 | 3,78 | 2,71 | 604 / 534 632 | 117,6 |
| `driver_fog` | 3D | 10 942 | **5,30** [4,67–5,33] | **6,59** [6,25–6,60] | 7,25 [7,21–9,73] | 5,61 | 517,50 | 7 / 7 / 7 / 6 | 3,49 | 2,01 | 250 / 263 213 | 117,7 |

#### Svět `stress`

| Pohled | Typ | Snímků celkem | P50 [min–max] (ms) | P95 [min–max] (ms) | P99 [min–max] (ms) | Průměr (ms) | Max (ms) | Hitche (>33,3 / >40 / >50 / >100 ms) | `main` (ms) | `render` (ms) | Draw calls / Primitiva | VRAM (MB) |
|---|---|---:|---|---|---|---|---:|---|---:|---:|---:|---:|
| `map` | 2D | 2 646 | **9,46** [8,09–9,48] | **10,52** [9,38–10,94] | 11,36 [10,80–11,45] | 9,29 | 513,47 | 1 / 1 / 1 / 1 | 6,16 | 3,02 | 600 / 148 522 | 71,5 |
| `crowd_2d` | 2D | 2 907 | **8,11** [8,01–8,23] | **9,68** [9,46–10,20] | 11,51 [11,23–20,66] | 8,20 | 499,34 | 1 / 1 / 1 / 1 | 6,20 | 1,87 | 217 / 48 117 | 96,6 |
| `near` | 3D | 1 833 | **12,46** [12,21–12,93] | **13,85** [13,39–19,12] | 15,60 [15,31–20,44] | 13,06 | 515,91 | 2 / 2 / 2 / 2 | 9,70 | 3,22 | 682 / 457 010 | 123,3 |
| `cab` | 3D | 2 005 | **11,82** [11,57–11,89] | **13,28** [13,17–13,35] | 14,62 [14,59–17,14] | 11,86 | 514,78 | 7 / 1 / 1 / 1 | 9,60 | 2,11 | 247 / 280 276 | 123,5 |
| `driver` | 3D | 1 778 | **12,41** [11,96–12,55] | **13,71** [13,64–19,01] | 18,63 [16,28–22,74] | 13,47 | 527,76 | 4 / 4 / 4 / 4 | 9,69 | 3,41 | 416 / 381 462 | 123,4 |
| `crowd` | 3D | 1 895 | **12,17** [12,12–12,29] | **13,64** [13,48–13,76] | 16,12 [15,55–16,14] | 12,86 | 530,97 | 2 / 2 / 2 / 2 | 9,72 | 3,05 | 423 / 428 788 | 123,7 |
| `parking` | 3D | 2 002 | **11,19** [10,63–11,94] | **13,03** [12,70–13,25] | 15,43 [13,35–22,88] | 11,77 | 524,37 | 4 / 3 / 3 / 3 | 9,09 | 2,14 | 530 / 560 057 | 115,2 |
| `depot` | 3D | 1 907 | **12,16** [12,13–12,39] | **13,44** [13,18–13,61] | 16,18 [14,75–16,24] | 12,71 | 514,49 | 2 / 2 / 2 / 2 | 9,52 | 3,15 | 705 / 563 160 | 123,3 |
| `driver_fog` | 3D | 4 684 | **10,76** [10,20–11,31] | **14,54** [13,74–16,82] | 19,20 [19,09–23,89] | 12,93 | 531,76 | 15 / 15 / 14 / 14 | 9,03 | 4,03 | 307 / 287 972 | 123,5 |

- **Všechny pohledy na PC jsou výrazně pod limitem P95 ≤ 33,3 ms** (medián P95: `4,8–7,1 ms` pro `regular`, `9,7–14,5 ms` pro `stress`).
- **Původ ~500 ms špiček (`max` 499–532 ms):** v `top_slowest_frames` je patrné, že téměř každý ~500 ms hitch leží téměř celý uvnitř **`render_phase_ms` (`491–524 ms`)**, zatímco `main_update_ms` v těchto snímcích činí jen `1,9–11,7 ms`. Jde o tentýž GPU/driver stall (`gl_compatibility` / NVIDIA na notebooku) pozorovaný už v [work/character-art-iii.md](character-art-iii.md).

### 3B. Latence přepnutí 2D ↔ 3D (`switch_diag`)

| Svět | Přechod | `set_mode_ms` (ms) | `build_ms` / `culled` | `first_frame_ms` (ms) |
|---|---|---|---|---|
| `regular` | `cold_2d_to_3d` | **393,83** | `build = 389,03 ms` | **416,66** |
| `regular` | `warm_2d_to_3d` (1. / 2. / 3. cyklus) | 5,14 / 5,47 / 5,52 | — | **225,78** / 22,19 / 23,52 |
| `regular` | `warm_3d_to_2d` (1. / 2. / 3. cyklus) | 12,82 / 1,92 / 2,16 | `culled = 3` | 28,32 / 16,76 / 16,59 |
| `stress` | `cold_2d_to_3d` | **363,32** | `build = 357,61 ms` | **400,44** |
| `stress` | `warm_2d_to_3d` (1. / 2. / 3. cyklus) | 6,82 / 7,22 / 6,66 | — | **194,09** / 34,87 / 33,02 |
| `stress` | `warm_3d_to_2d` (1. / 2. / 3. cyklus) | 29,90 / 3,17 / 3,49 | `culled = 3` | 52,49 / 25,19 / 24,26 |

První teplý přechod `2D → 3D` má ještě GPU/shader dojezd v `first_frame_ms` (`225,8 ms` / `194,1 ms`), další teplé přepnutí klesají na `22–35 ms` (`set_mode` `5–7 ms`). První `3D → 2D` je pomalejší (`12,8–29,9 ms` v `set_mode`), pak `1,9–3,5 ms`.

### 3C. Režie instrumentace (`stress`, `cbd4379` vs `53898ca` `diag_off` vs `diag_on`)

| Pohled | `smooth` `main` (ms) | `diag_off` `main` (ms) | `diag_on` `main` (ms) | Δ vypnutá (`diag_off − smooth`) | Δ zapnutá (`diag_on − diag_off`) | `P95` `smooth` / `diag_off` / `diag_on` | Volání sond / snímek |
|---|---:|---:|---:|---:|---:|---|---:|
| `map` | 6,16 | 6,42 | 6,25 | +0,26 | −0,17 | 10,52 / 11,04 / 10,77 | 140,7 |
| `crowd_2d` | 6,20 | 5,93 | 7,28 | −0,27 | **+1,35** | 9,68 / 8,97 / 12,29 | 143,0 |
| `near` | 9,70 | 9,47 | 9,88 | −0,22 | +0,41 | 13,85 / 13,65 / 13,94 | 156,0 |
| `cab` | 9,60 | 9,57 | 10,02 | −0,03 | +0,46 | 13,28 / 13,13 / 14,27 | 156,8 |
| `driver` | 9,69 | 9,99 | 11,42 | +0,30 | **+1,44** | 13,71 / 17,55 / 19,30 | 165,6 |
| `crowd` | 9,72 | 9,67 | 11,48 | −0,05 | **+1,81** | 13,64 / 13,96 / 19,03 | 168,6 |
| `parking` | 9,09 | 10,87 | 10,27 | +1,78 | −0,60 | 13,03 / 18,86 / 14,23 | 155,9 |
| `depot` | 9,52 | 10,25 | 10,71 | +0,73 | +0,46 | 13,44 / 18,19 / 17,30 | 160,0 |
| `driver_fog` | 9,03 | 9,36 | 9,21 | +0,33 | −0,14 | 14,54 / 17,40 / 13,98 | 157,1 |

Vypnutý gate (`diag_off`) je ve většině pohledů v rámci šumu běhu (`−0,27 až +0,33 ms`, v `parking` jednorázová variace `10,87 ms`); zapnutá diagnostika (`diag_on`) přidává typicky `~0,4–1,8 ms/f` a zkresluje P95.

### 3D. Per-skript `_draw`, `queue_redraw` a `_process` (`53898ca` + `-ScriptDiag`, medián 2 běhů)

Následující tabulky ukazují skutečný vlastní (`exclusive`) čas v **µs/snímek** (u `cargo.gd` na 2D mapě navíc rozlišen vlastní čas `draw:cargo.gd` a vnořený `cargo.draw_character`, aby nic nebylo započítáno dvakrát). Poznámka k `driver_fog`: trvá **20 s** (ostatní pohledy 8 s), takže absolutní počty `draws`/`queues` za běh jsou vyšší.

#### `_draw()` a `queue_redraw()` — `stress` (vybrané klíčové pohledy 2D a 3D)

| Skript / uzel | 2D `map` (760 fr): draws / queues / **µs/f** | 2D `crowd_2d` (848 fr): draws / queues / **µs/f** | 3D `near` (607 fr): draws / queues / **µs/f** | 3D `crowd` (553 fr): draws / queues / **µs/f** | 3D `driver_fog` (20 s, 1616 fr): draws / queues / **µs/f** |
|---|---:|---:|---:|---:|---:|
| `rail_feature.gd` | 2 380 / 2 380 / **417,0** | 2 372 / 2 372 / **438,8** | 1 780 / 1 780 / **405,6** | 1 583 / 1 583 / **417,3** | 1 874 / 1 874 / **165,1** |
| `smoke.gd` | 724 / 724 / **151,8** | 798 / 798 / **168,6** | 575 / 575 / **159,6** | 522 / 522 / **167,2** | 674 / 674 / **62,7** |
| `train.gd#Node2D` (`_wait_indicator`) | 578 / 589 / **54,4** | 686 / 696 / **73,1** | 476 / 486 / **68,6** | 440 / 452 / **75,9** | 3 635 / 3 654 / **187,3** |
| `road_car.gd` | 182 / 152 / **13,2** | 200 / 170 / **15,1** | 139 / 133 / **11,0** | 140 / 134 / **13,6** | 388 / 382 / **14,1** |
| `cargo.gd` (tělo `_draw`) | 365 / 312 / **206,3** | 797 / 502 / **146,4** | 389 / 331 / **3,0** | 592 / 318 / **4,2** | 934 / 796 / **2,4** |
| `cargo.draw_character` (vnořený) | 364 / — / **32,8** | 796 / — / **72,4** | 0 / — / **0,0** | 0 / — / **0,0** | 0 / — / **0,0** |
| `weather.gd#Mist` | 0 / 0 / **0,0** | 0 / 0 / **0,0** | 0 / 0 / **0,0** | 0 / 0 / **0,0** | 1 616 / 1 616 / **2,8** |
| `toolbar.gd#ToolButton` | 18 / — / **1,6** | 18 / — / **1,5** | 6 / — / **0,4** | 6 / — / **0,7** | 6 / — / **0,2** |
| `train.gd#Car` | 9 / 18 / **0,2** | 9 / 18 / **0,3** | 9 / 18 / **0,3** | 9 / 18 / **0,5** | 13 / 26 / **0,2** |

#### `_draw()` a `queue_redraw()` — `regular`

| Skript / uzel | 2D `map` (1 564 fr): draws / queues / **µs/f** | 2D `crowd_2d` (1 834 fr): draws / queues / **µs/f** | 3D `near` (1 316 fr): draws / queues / **µs/f** | 3D `crowd` (1 230 fr): draws / queues / **µs/f** | 3D `driver_fog` (20 s, 3 352 fr): draws / queues / **µs/f** |
|---|---:|---:|---:|---:|---:|
| `rail_feature.gd` | 1 982 / 1 982 / **170,6** | 2 322 / 2 322 / **179,7** | 1 640 / 1 640 / **169,3** | 1 518 / 1 518 / **173,6** | 1 575 / 1 575 / **64,5** |
| `smoke.gd` | 1 479 / 1 479 / **86,2** | 1 745 / 1 745 / **94,5** | 1 258 / 1 258 / **88,1** | 1 176 / 1 176 / **94,8** | 1 358 / 1 358 / **35,7** |
| `train.gd#Node2D` (`_wait_indicator`) | 679 / 686 / **31,2** | 895 / 902 / **35,0** | 594 / 601 / **35,3** | 555 / 562 / **38,6** | 3 926 / 3 935 / **97,5** |
| `cargo.gd` (tělo `_draw`) | 690 / 630 / **208,8** | 953 / 680 / **27,9** | 630 / 572 / **2,2** | 826 / 546 / **2,6** | 1 129 / 993 / **1,4** |
| `cargo.draw_character` (vnořený) | 689 / — / **27,6** | 952 / — / **34,8** | 0 / — / **0,0** | 0 / — / **0,0** | 0 / — / **0,0** |
| `road_car.gd` | 34 / 26 / **1,2** | 33 / 25 / **1,1** | 32 / 24 / **1,4** | 32 / 24 / **1,6** | 180 / 172 / **3,8** |
| `weather.gd#Mist` | 0 / 0 / **0,0** | 0 / 0 / **0,0** | 0 / 0 / **0,0** | 0 / 0 / **0,0** | 3 352 / 3 352 / **2,4** |
| `train.gd#Car` | 7 / 12 / **0,1** | 7 / 12 / **0,1** | 7 / 12 / **0,1** | 7 / 12 / **0,1** | 8 / 14 / **0,1** |

#### Největší `_process()` sondy (`exclusive_us/f`, bez dvojího započítání)

| Sonda | `regular/map` | `regular/near` | `stress/map` | `stress/near` | `stress/crowd` | `stress/driver_fog` |
|---|---:|---:|---:|---:|---:|---:|
| `traffic.advance` | 851,3 | 902,6 | 2 998,6 | 3 231,0 | 4 067,5 | 3 279,3 |
| `traffic.process` (vlastní režie) | 96,9 | 103,8 | 331,6 | 352,7 | 429,9 | 367,3 |
| `traffic.grid_build` + `grid_index` | — | — | 122,1 | 129,9 | 154,4 | 131,3 |
| `view.sync` (vlastní režie; inclusive `3 326–3 859`) | 0,0 | 583,8 | 0,0 | 1 692,6 | 1 800,2 | 1 619,1 |
| `train.process` | 353,3 | 361,4 | 879,5 | 885,3 | 889,4 | 402,7 |
| `proc:rail_feature.gd` (20×/f) | 222,8 | 222,8 | 345,9 | 358,2 | 366,6 | 290,8 |
| `proc:main.gd` | 57,9 | 57,7 | 117,0 | 114,3 | 161,5 | 111,7 |
| `proc:rail_crossings.gd` | 53,1 | 51,8 | 58,5 | 59,6 | 61,5 | 58,3 |
| `proc:road_car.gd` (10× / 32×/f) | 15,2 | 16,5 | 51,0 | 54,2 | 58,5 | 54,2 |
| `proc:smoke.gd` | 18,6 | 18,3 | 26,0 | — | — | 16,5 |

---

## 4. Rozdělení času snímku na kategorie (kresba vs simulace, 2D vs 3D)

Všechny hodnoty jsou z diagnostických běhů (`53898ca` + `-ScriptDiag`), v **ms na snímek** (součet exkluzivních kategorií = `main_update_ms`), plus oddělený GPU/render čas `render_phase_ms` a `viewport_cpu_ms` / `viewport_gpu_ms`.

| Svět / Pohled | `main_update` (ms) | **2D `_draw`** (ms, %) | **Simulace (`traffic+train`)** (ms, %) | **3D view sync/ctrl** (ms, %) | **Ostatní `_process`** (ms, %) | **Neměřený zbytek** (ms, %) | `render_phase` (ms) | `vp_cpu` / `vp_gpu` (ms) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `regular/map` (2D) | 2,50 | **0,526** (21,0 %) | **1,302** (52,1 %) | **0,000** (0,0 %) | 0,402 (16,1 %) | 0,269 (10,8 %) | 2,56 | 0,00 / 0,00 |
| `regular/crowd_2d` (2D) | 2,42 | **0,374** (15,5 %) | **1,350** (55,8 %) | **0,000** (0,0 %) | 0,447 (18,5 %) | 0,248 (10,2 %) | 1,90 | 0,00 / 0,00 |
| `regular/near` (3D) | 3,71 | **0,297** (8,0 %) | **1,368** (36,9 %) | **1,380** (37,2 %) | 0,402 (10,8 %) | 0,266 (7,2 %) | 2,33 | 1,07 / 1,00 |
| `regular/cab` (3D) | 3,82 | **0,305** (8,0 %) | **1,372** (35,9 %) | **1,456** (38,1 %) | 0,410 (10,7 %) | 0,273 (7,1 %) | 2,08 | 0,77 / 0,69 |
| `regular/driver` (3D) | 3,80 | **0,296** (7,8 %) | **1,342** (35,3 %) | **1,483** (39,0 %) | 0,404 (10,6 %) | 0,271 (7,1 %) | 2,11 | 0,95 / 0,86 |
| `regular/crowd` (3D) | 4,10 | **0,312** (7,6 %) | **1,386** (33,8 %) | **1,641** (40,0 %) | 0,470 (11,5 %) | 0,288 (7,0 %) | 2,34 | 1,01 / 0,86 |
| `regular/parking` (3D) | 3,65 | **0,296** (8,1 %) | **1,325** (36,3 %) | **1,368** (37,5 %) | 0,397 (10,9 %) | 0,260 (7,1 %) | 2,07 | 0,88 / 0,90 |
| `regular/depot` (3D) | 3,75 | **0,312** (8,3 %) | **1,377** (36,7 %) | **1,389** (37,0 %) | 0,402 (10,7 %) | 0,268 (7,1 %) | 2,77 | 1,09 / 0,97 |
| `regular/driver_fog` (3D) | 3,46 | **0,205** (5,9 %) | **1,142** (33,0 %) | **1,475** (42,6 %) | 0,378 (10,9 %) | 0,264 (7,6 %) | 2,41 | 0,79 / 0,76 |
| `stress/map` (2D) | 6,25 | **0,877** (14,0 %) | **4,332** (69,3 %) | **0,000** (0,0 %) | 0,642 (10,3 %) | 0,403 (6,4 %) | 4,26 | 0,00 / 0,00 |
| `stress/crowd_2d` (2D) | 7,28 | **0,916** (12,6 %) | **5,100** (70,1 %) | **0,000** (0,0 %) | 0,803 (11,0 %) | 0,460 (6,3 %) | 2,01 | 0,00 / 0,00 |
| `stress/near` (3D) | 9,88 | **0,649** (6,6 %) | **4,599** (46,5 %) | **3,510** (35,5 %) | 0,661 (6,7 %) | 0,462 (4,7 %) | 3,16 | 1,32 / 1,68 |
| `stress/cab` (3D) | 10,02 | **0,644** (6,4 %) | **4,625** (46,2 %) | **3,628** (36,2 %) | 0,658 (6,6 %) | 0,469 (4,7 %) | 2,47 | 0,97 / 1,46 |
| `stress/driver` (3D) | 11,42 | **0,693** (6,1 %) | **5,589** (48,9 %) | **3,901** (34,2 %) | 0,719 (6,3 %) | 0,522 (4,6 %) | 3,60 | 1,28 / 1,88 |
| `stress/crowd` (3D) | 11,48 | **0,679** (5,9 %) | **5,541** (48,3 %) | **3,972** (34,6 %) | 0,775 (6,8 %) | 0,513 (4,5 %) | 2,84 | 1,28 / 1,49 |
| `stress/parking` (3D) | 10,27 | **0,656** (6,4 %) | **4,762** (46,4 %) | **3,683** (35,9 %) | 0,684 (6,7 %) | 0,484 (4,7 %) | 2,23 | 1,16 / 1,89 |
| `stress/depot` (3D) | 10,71 | **0,675** (6,3 %) | **5,101** (47,6 %) | **3,733** (34,9 %) | 0,703 (6,6 %) | 0,498 (4,6 %) | 3,40 | 1,41 / 1,50 |
| `stress/driver_fog` (3D) | 9,21 | **0,435** (4,7 %) | **4,181** (45,4 %) | **3,567** (38,7 %) | 0,588 (6,4 %) | 0,444 (4,8 %) | 3,03 | 1,01 / 1,68 |

### Hlavní závěry rozdělení 2D vs 3D

1. **Zbytečná 2D kresba ve 3D po opravě O1+O2 stále běží na ~74 % ceny 2D mapy:**
   Na `stress` bere `2D _draw` ve 3D (`near`–`crowd`) **`0,644–0,693 ms/f`** (vs `0,877 ms/f` na 2D mapě). Z toho téměř vše tvoří 3 zdroje:
   - **`rail_feature.gd`**: **`~399–425 µs/f`** v `_draw()` (a dalších **`~357–375 µs/f`** v `proc:rail_feature.gd`).
   - **`smoke.gd`**: **`~157–170 µs/f`** v `_draw()` (+ `~26–29 µs/f` v `_process`).
   - **`train.gd#Node2D` (`_wait_indicator`)**: **`~69–79 µs/f`** (v `driver_fog` až **`187,3 µs/f`** při častějším zastavování).
2. **Co dříve budilo podezření, ale ve 3D stojí málo:**
   - **`road_car.gd` `_draw`**: pouze **`~11–14 µs/f`** na `stress` (kreslí jen při změně / stavu; simulace v `proc:road_car.gd` je `~54–61 µs/f`).
   - **`cargo.gd` (postavičky):** po O1 brzkém návratu kleslo z `239 µs/f` (`map`) a `219 µs/f` (`crowd_2d`) na **`2,4–4,2 µs/f`** ve 3D.
   - **`weather.gd#Mist` (`driver_fog`):** **`1 616×`** `queue_redraw` / `_draw` za 20 s znamená jen **`2,8 µs/f`** (brzký návrat).
3. **3D práce ve 2D pohledu (`map`, `crowd_2d`):**
   - `3D view sync/ctrl` i `vp_cpu`/`vp_gpu` jsou **`0,000 ms/f`** (`view_mode.gd` v `MAP` přeskakuje `sync` a `SubViewport` má `UPDATE_DISABLED`).
4. **Nezapočítaný zbytek `main_update` (`0,25–0,52 ms`, jen 4,5–10,8 %):**
   - Odpovídá internímu `CanvasItem` draw-list flushování v enginu Godot, `_process` bez sond a režii rámce. Sondy tak pokrývají **89–95 %** celého `main_update_ms`.

---

## 5. Mobilní měření: připravené PowerShell příkazy (**NESPOUŠTĚT** v tomto kroku)

> [!CAUTION]
> **Bezpečnostní pravidla pro pozdější mobilní běh:**
> - Použij výhradně benchmark balíček `cz.vlacky.hra.benchmark`, **vždy** s `-KeepInstalled` a `-Device <id>`. Nikdy neodinstalovávej benchmark ani nepřepisuj běžnou hru `cz.vlacky.hra`, `user://` nebo nastavení Family Linku.
> - Na tomto PC volej výhradně SDK `adb.exe` (`C:\Users\drad\AppData\Local\Android\Sdk\platform-tools\adb.exe`); `adb` z `PATH` shazuje ADB server i bezdrátové spojení přes Tailscale.
> - **Měření plynulosti** sestavuj z **`cbd4379`** (bez dočasných sond `53898ca`). **Diagnostiku `-ScriptDiag`** sestavuj z **`53898ca`**.
> - Logy a APK ukládej jen do `%TEMP%\vlacky-maint-vi-a\`. Limity: **Galaxy Tab A7 ≤ 40 ms**, **Moto G73 ≤ 33,3 ms**.

### Příprava APK na PC (bez připojeného zařízení)

```powershell
$root = "$env:TEMP\vlacky-maint-vi-a"
New-Item -ItemType Directory -Force -Path $root | Out-Null

# 1) Plynulost + 2D<->3D switch APK z commitu cbd4379 (čisté herní skripty):
#    (v worktree přepni/checkout cbd4379 do oddělené složky nebo před a po buildu zkontroluj revizi)
.\tools\android.ps1 -Release -View3DProbe -Output "$root\vlacky-bench-cbd4379-smooth.apk"

# 2) Diagnostické APK s per-skript sondami z commitu 53898ca:
.\tools\android.ps1 -Release -View3DProbe -Output "$root\vlacky-bench-53898ca-diag.apk"
```

### Galaxy Tab A7 (USB, `-Device R9TR30LB53J`)

```powershell
$adb = 'C:\Users\drad\AppData\Local\Android\Sdk\platform-tools\adb.exe'
& $adb devices
$dev = 'R9TR30LB53J'
$smoothApk = "$env:TEMP\vlacky-maint-vi-a\vlacky-bench-cbd4379-smooth.apk"
$diagApk   = "$env:TEMP\vlacky-maint-vi-a\vlacky-bench-53898ca-diag.apk"

# A) Plynulost regular + stress (2-3x opakování; první běh aktualizuje přes install -r, další použijí -ReuseInstalled)
foreach ($r in 1..3) {
    foreach ($fx in @('regular','stress')) {
        $reuse = if ($r -eq 1 -and $fx -eq 'regular') { @{} } else { @{ ReuseInstalled = $true } }
        .\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $smoothApk @reuse `
            -Fixture $fx -Profile gameplay -IncludeCrowd -TimeoutSeconds 450
    }
}

# B) Latence přepnutí 2D <-> 3D (na cbd4379)
foreach ($fx in @('regular','stress')) {
    .\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $smoothApk -ReuseInstalled `
        -Fixture $fx -Profile gameplay -PeopleViews map,near -SwitchDiag -TimeoutSeconds 300
}

# C) Per-script diagnostika (instalace diagApk z 53898ca -> pak -ReuseInstalled)
.\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $diagApk `
    -Fixture regular -Profile gameplay -IncludeCrowd -ScriptDiag -TimeoutSeconds 450
.\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $diagApk -ReuseInstalled `
    -Fixture stress -Profile gameplay -IncludeCrowd -ScriptDiag -TimeoutSeconds 450

# D) Po dokončení volitelně vrať čisté smoothApk přes install -r (-KeepInstalled zůstává zachováno)
```

### Moto G73 5G (Tailscale bezdrátové ADB, `-Device 100.80.203.28:<port>`)

```powershell
$adb = 'C:\Users\drad\AppData\Local\Android\Sdk\platform-tools\adb.exe'
$port = '<PORT_Z_NASTAVENI_TEL>'   # zkontrolovat v Nastaveni -> Moznosti pro vyvojare -> Bezdratove ladeni
& $adb connect "100.80.203.28:$port"
& $adb devices
$dev = "100.80.203.28:$port"
$smoothApk = "$env:TEMP\vlacky-maint-vi-a\vlacky-bench-cbd4379-smooth.apk"
$diagApk   = "$env:TEMP\vlacky-maint-vi-a\vlacky-bench-53898ca-diag.apk"

# Telefon musí být odemčený, probuzený a na nabíječce (při výpadcích spouštěj smyčku `& $adb connect $dev` každých 15 s).
foreach ($r in 1..3) {
    foreach ($fx in @('regular','stress')) {
        $reuse = if ($r -eq 1 -and $fx -eq 'regular') { @{} } else { @{ ReuseInstalled = $true } }
        .\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $smoothApk @reuse `
            -Fixture $fx -Profile gameplay -IncludeCrowd -TimeoutSeconds 450
    }
}

foreach ($fx in @('regular','stress')) {
    .\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $smoothApk -ReuseInstalled `
        -Fixture $fx -Profile gameplay -PeopleViews map,near -SwitchDiag -TimeoutSeconds 300
}

.\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $diagApk `
    -Fixture regular -Profile gameplay -IncludeCrowd -ScriptDiag -TimeoutSeconds 450
.\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $diagApk -ReuseInstalled `
    -Fixture stress -Profile gameplay -IncludeCrowd -ScriptDiag -TimeoutSeconds 450
```
