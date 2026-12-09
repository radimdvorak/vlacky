# Maintenance VI-C – zbytková práce 3D stromu ve 2D (diagnostika)

Stav: **uzavřeno bez produkční změny** (2026-12-09). Výchozí revize `78c263ac36cbab1adfb73adeddd24a90785ca178` (`maintenance/vi-c-rendering-audit`); `scripts/` je beze změny (`git diff origin/main -- scripts/` prázdný). Měřeno na PC (RTX 4060, 1280×720) a jednou na Galaxy Tab A7 (`R9TR30LB53J`, SM-T500, Adreno 610, 1280×768). Moto G73 nebyl použit. 2026-12-10: po nezávislém review opraveno `spawn` (2D baseline jen S4), `main_update` přes `_pre_draw_usec` a odstraněno prázdné `probes`; VI-C čísla se nepřeměřovala.

## 1. Co se měřilo

- Oprava diagnostiky: `_run_switch_diag` v `experiments/view3d/comparison.gd` pro S4 nastavuje večer, takže lampy skutečně svítí (případy S4 už večer běžely).
- Nový pre-3D baseline: `Experiment.skip_initial_3d` + `spawn(..., start_in_2d=true)` jen pro S4; ostatní `-SwitchDiag` si nechávají původní teplý start ve 3D, takže `warm_2d_to_3d[0]` nemění význam. 2D mapa se změří před prvním postavením 3D stromu.
- Zbytková práce: přímé časování `LampLighting._process`, `StaticLampLight._process` a `FigureMove._process` v benchmarkovém kódu (engine processing je dočasně vypnutý); žádná nová sonda v `scripts/`.
- Doba návratu do 3D (teplý/studený), paměť (`Performance` static/video, objekty, uzly), census `_process` uzlů v podstromu 3D a doběh stínových masek po večerním přepnutí.

Příkazy (PC pod zámkem `%TEMP%\vlacky-bench-lock`):

```powershell
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S4 -SwitchDiag -Uncapped -TimeoutSeconds 300
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Post3dDiag -Uncapped -TimeoutSeconds 300
.\tools\experiment-3d-android.ps1 -Device R9TR30LB53J -KeepInstalled -Fixture stress -Scenario S4 -SwitchDiag -TimeoutSeconds 600
```

Android CLI `-Post3dDiag` neumí; jeden cílený běh použil existující `-SwitchDiag`, který Android podporuje. `experiment-3d-android.ps1` zůstal beze změny; v `tablet_entry.gd` je jen zkrácení metadat pro logcat (detail jede na samostatných řádcích).

## 2. Výsledky (a)–(d)

S4, večer, 6 lamp; `gameplay_s4`, produkční `O1+O2+B1A+B1B+B1C+B1D`, frame guard on.

| Měření | PC mean / P50 / P95 (ms) | A7 mean / P50 / P95 (ms) |
|---|---|---|
| (a) 2D mapa před prvním 3D | 22,39 / 21,78 / 25,04 (90 snímků) | 73,12 / 69,07 / 83,03 (28) |
| (a2) 2D mapa po postavení 3D, před vstupem | 22,41 / 22,11 / 24,18 (90) | 60,39 / 56,18 / 72,91 (34) |
| (b) 2D mapa po návratu z 3D | 23,40 / 22,82 / 26,52 (129) | 64,95 / 63,36 / 68,58 (47) |
| (c) lampy: 2D svítí / 3D entries / `lit_3d` / `lights_3d` | 6/6 / 6 / true / 0 | 6/6 / 6 / true / 0 |
| 2D mapa s procesy kandidátů vypnutými | 21,75 / 21,62 / 23,24 (92) | 63,52 / 62,76 / 69,95 (32) |
| 2D mapa s procesy kandidátů zapnutými | 21,97 / 21,60 / 23,94 (92) | 64,26 / 63,90 / 67,60 (32) |

- `lights_3d = 0` v širokém nadhledu je správně (hybridní lampy mají v nadhledu LOD 0); svícení ověřuje `lit_2d = 6/6`, `entries_3d = 6` a `lit_3d = true`.
- Rozdíl A/B je v šumu/driftu (na A7 0,7–1,4 ms); závěr stojí na přímém časování, ne na rozdílu snímků.
- Studie (a2) se od (a) liší jen postaveným 3D stromem: mean se na PC nezměnil (22,39 → 22,41), na A7 měření ovlivnil drift/pořadí.

**Teplý návrat do 3D (kontext):**

| | PC | A7 |
|---|---|---|
| 2D→3D `set_mode` (1./2./3. teplý) | 37,24 / 7,95 / 7,86 ms | 115,53 / 23,85 / 24,46 ms |
| 2D→3D první snímek | 289,68 / 44,71 / 42,69 ms | 630,52 / 138,64 / 131,77 ms |
| 3D→2D `set_mode` | 4,02 / 3,66 / 3,96 ms | 12,70 / 12,92 / 12,74 ms |
| 3D→2D první snímek | 80,95 / 54,89 / 57,61 ms | 236,14 / 153,97 / 144,83 ms |
| studený 2D→3D (`set_mode` / build / první snímek) | 452,57 / 446,39 / 518,48 ms | 2 482,45 / 2 461,45 / 2 719,72 ms |

A7 studený build je delší než dřívější diagnostika bez večera (1,63 s). Nabízí se souvislost s večerními maskami a statickým osvětlením lamp, ale rozdíl jsme nerozložili; není to regresní měření produkce.

## 3. CPU režie kandidátů

Přímé volání `_process` s vypnutým engine processingem; „steady“ je smyčka slotů, „selection“ je tick každých 0,25 s. Amortizace při 60 FPS = steady + selection/15.

| Kandidát | PC | A7 |
|---|---:|---:|
| `LampLighting._process` steady | 3,52 µs/f | 14,58 µs/f |
| `LampLighting._process` selection tick | 8,05 µs / 0,25 s | 30,30 µs / 0,25 s |
| `LampLighting` amortizovaně | **4,97 µs/f = 0,0050 ms/f** | **19,29 µs/f = 0,0193 ms/f** |
| `StaticLampLight._process` | 0,42 µs/f | 1,22 µs/f |
| `FigureMove._process` | 0,49 µs/f (ale neběží) | 1,47 µs/f (ale neběží) |

- `FigureMove` má v klidu `set_process(false)`; census v 2D po 3D vidí jen `lamp_lighting.gd` a `static_lamp_light.gd`. Kandidát `FigureMove._process` tedy není reálná práce.
- Celkem zbývá **0,005 ms/f na PC** a **0,019 ms/f na A7**, tj. ~0,02–0,03 % snímku 2D mapy. Je to vlastní práce funkcí; dispatch enginu a cache efekty nejsou zahrnuté.
- Práce lamp je v 2D technicky opakovaná (kamera se nehýbe), ale úspora je hluboko pod šumem a pod cenou jakékoli změny; neimplementováno.

## 4. Doběh stínových masek

- PC: `painted_shadows = false`, `hybrid_shadows = false`, `ground_shadow_nodes = 0`; žádný doběh (0 snímků, 0 ms). PC má masky vypnuté, takže tento kandidát na PC neexistuje.
- A7: `painted_shadows = true`. Po přepnutí večera ve 3D a okamžitém návratu do 2D: `pending_on_exit = true`, **1 snímek**, **152,76 ms** do dokončení, nejdelší snímek **135,63 ms**, `set_mode` 17,08 ms; po dokončení `pending = false`, 37 uzlů masek.
- Jde o jednorázovou práci večerního přechodu (předpočítání pro 3D), ne o trvalou práci neaktivního 2D pohledu. VI-A už vyloučilo pozastavení masek a uvolnění paměti kvůli zpomalení návratu do 3D. Případné odložení přestavby na další vstup do 3D by ušetřilo tento 1×135 ms snímek, ale riskuje staré masky v prvních 3D snímcích a pomalejší vstup; **neimplementováno**.

## 5. Paměť a uzly po resetu

| | PC: před 3D / po stavbě / po návratu / po resetu | A7: před 3D / po stavbě / po návratu / po resetu |
|---|---|---|
| static MB | 96,25 / 112,67 / 116,95 / 114,09 | 0 / 0 / 0 / 0 (Android static 0) |
| video MB | 88,12 / 113,28 / 130,23 / 133,14 | 116,45 / 142,26 / 145,04 / 148,84 |
| objekty | 4 062 / 6 120 / 7 384 / 7 359 | 4 360 / 6 550 / 7 773 / 7 761 |
| uzly 3D podstromu | 9 / 842 / 1 008 / 1 028 | 9 / 916 / 1 034 / 1 062 |
| `static_root` děti | 0 / 376 / 376 / 376 | 0 / 402 / 402 / 400 |
| masky (uzly) | 0 / 0 / 0 / 0 | 0 / 39 / 39 / 37 |

- Po resetu světa zůstává postavený 3D strom (uzly, materiály, textury) jako záměrná cache pro teplý návrat; objekty klesly (PC 7 384 → 7 359, A7 7 773 → 7 761), na PC klesl i static (116,95 → 114,09 MB); A7 video 145,04 → 148,84 MB (static 0) je v rozptylu. Žádný růstový trend, který by ukazoval na leak.
- Zůstávají jen dva `_process` uzly (`lamp_lighting`, `static_lamp_light`); `ViewMode._process` v MAP končí hned, `FigureMove` je vypnutý. Uvolnění této cache by zrychlilo uvolnění paměti, ale zpomalilo návrat do 3D (VI-A); neimplementováno.

## 6. Rozhodnutí

**VI-C se uzavírá bez produkční změny.** Zbytková režie 3D stromu ve 2D je 0,005 ms/f (PC) a 0,019 ms/f (A7), tedy zanedbatelná a hluboko pod rozptylem snímků. Doběh masek je jednorázová večerní příprava (1 snímek/152,8 ms na A7), kterou VI-A vědomě nechává běžet kvůli rychlému a správnému návratu do 3D. Paměť po resetu je záměrná cache, ne leak. Nemá smysl zavádět nový kód.

## 7. Ověření a otevřené body

- `tests/run.ps1 -Suite view`: **2 079 kontrol, 0 selhaných sad** (23,80 s po opravách; původně 25,76 s).
- PC: dva běhy (S4 switch + post3d diag), žádná matice ani ABBA. PC masky jsou vypnuté, doběh masek je proto měřený jen na A7.
- Ověření kompatibility 2026-12-10: `-Fixture stress -SwitchDiag` bez S4 vrátil `warm_2d_to_3d[0].set_mode_ms = 3,73 ms` (cold `301,10 ms`), první snímek 130,56 ms a další 21,64/23,07 ms; neposlal `BENCH_2D_VS_3D_*`. S4 smoke běh vypsal všechna VI-C pole, lampy 6/6 a tail bez `probes`; `main_update` už počítá `_process` (15,28 ms před 3D vs 12,74 ms po návratu). Tato čísla nejsou nové VI-C výsledky, jen ověření harnesse.
- A7: jeden cílený běh, 25,5–26,5 °C, bez ABBA. Čísla případů S4 v tomto běhu jsou vyšší než ve VI-B1 (map P50 83,66 vs 68,9 ms); je to jednorázová diagnostika, nikoli regresní měření, a závěr o zbytkové režii na nich nezávisí.
- Neověřeno: přesné rozdělení práce masek (`work_ms`/`upload_ms`) při tomto běhu; Moto G73; vizuální kontrola 2D po večerním přepnutí (mimo rozsah diagnostiky); `Performance.MEMORY_STATIC` je na Androidu 0.
- Android parser automaticky nesbírá `BENCH_2D_VS_3D_*`; data A7 jsou z ručního výtahu logu (`results.json` obsahuje jen kompaktní `switch_diag`).
- JSON: [benchmarks/maintenance-vi-c-2d-after-3d-2026-12-09.json](benchmarks/maintenance-vi-c-2d-after-3d-2026-12-09.json). Logy a APK zůstaly v tempu.
