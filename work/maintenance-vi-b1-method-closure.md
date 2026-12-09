# Maintenance VI-B1 – uzavření metodických nedostatků VI-A

Stav: **statická kontrola hotova; žádné měření na zařízeních.** Výchozí revize `300f47d` (`maintenance/vi-a-rendering-audit`). Sondová větev `maintenance/vi-a-diag-probes` (`5e54db9`, **DO NOT MERGE**) se četla jen přes `git archive`, nemergovala se. Nic v `scripts/`, `PLAN.md`, `CHANGELOG.md`, verzi ani pipeline se neměnilo.

Nové nástroje (jen čtou):

- `tools/check-probe-pairing.py` – řídicí tok `d_begin`/`d_end` a `begin`/`end` po funkcích (úkol 1).
- `tools/check-bench-docs.py` – porovnání čísel v dokumentech s JSON (úkol 3).

## Shrnutí

| # | Úkol | Výsledek |
|---|---|---|
| 1 | Párování sond | Na `5e54db9` analyzátor **nenašel žádný nepárový tok** (0 chyb toku). Tři místa mají jiný počet `begin`/`end`, ale tok je vyvážený předčasným `end`. Zkreslení exclusive/inclusive z toho nevzniká. |
| 2 | Exclusive/inclusive a gating | Vzorce v `cpu_probe.gd` jsou správné. Plynulostní běhy nezapínají `detail_enabled` ani `script_diag`. Slabiny jsou v kódu a v pravidle pro `-ScriptDiag` (2.3). |
| 3 | Čísla v dokumentech vs JSON | `check-bench-docs.py` na opravených dokumentech: **exit 0, 0 neshod, 0 nenalezeno.** Neshody nalezené při vývoji skriptu a jejich opravy v dokumentech jsou v 3.2 (8 míst). |
| 4 | Dopad na závěry VI-A | **Nemění.** Největší změna je horní mez přejezdů pro diagnostický běh (0,47 → 0,44 ms/f, rozdíl 0,03 ms/f). Varianta B zůstává 0,47. |
| 5 | Verze `0.22.1` | **Není chyba vydání.** Pipeline verzi předává argumentem do kopie pro sestavení. Repozitářové hodnoty jsou zastaralé; ovlivní jen běhy přímo z checkoutu (5). |

## 1. Párování `Probe.d_begin` / `d_end`

### 1.1 Metoda

`tools/check-probe-pairing.py` parsuje GDScript podle odsazení a sleduje hloubku zásobníku přes `if/elif/else`, `match`, `for/while`, `break/continue`, `return`, konec funkce, `await` a lambdy. Běží ve třech režimech (obě sondy, jen hrubá `enabled`, jen podrobná `detail_enabled`); podmínky na `Probe.enabled`/`Probe.detail_enabled` vyhodnocuje podle režimu.

Ověření analyzátoru: syntetický soubor `sample.gd` se známými vadami (předčasný `return`, `await` uvnitř rámce, `break`/`continue`, `match`, lambda, `end` bez `begin`) – analyzátor je zachytil. Hlášení jsou v `%TEMP%`, do repozitáře se nedávala.

### 1.2 Výsledek na `5e54db9`

Analyzátor prošel 49 souborů se sondou: **0 nepárových toků**, **3 nesoulady počtu** (výstup `Nálezů celkem: 3`). Každý jsem ručně přečetl:

| Místo | begin / end | Proč je tok v pořádku |
|---|---|---|
| `scripts/vehicle_atlas.gd:28` `paint` | 1 / 2 | `d_begin` na ř. 39, předčasný `d_end` na ř. 42 (uvnitř větve), druhý `d_end` na ř. 54 |
| `scripts/view3d/ground_shadows.gd:463` `refresh` | 1 / 2 | `d_begin` na ř. 464, `d_end` na ř. 469 (předčasně), `d_end` na ř. 474 |
| `scripts/view3d/world_view.gd:1686` `sync` | 9 / 10 | `Probe.begin("view.sync")` na ř. 1688, předčasný `Probe.end()` na ř. 1697, normální konec na ř. 1764 |

Ostatní soubory zadání (`main.gd` 3/3, `rail_crossings.gd` 2/2, `roads.gd` 1/1, `track.gd` 1/1) mají **vyvážený počet** a analyzátor u nich nic nehlásí.

Falešný poplach analyzátoru na `lamp_lighting.gd` (`break` uvnitř vnitřní smyčky, která leží celá uvnitř rámce) jsem opravil v analyzátoru; ve skriptu chyba není.

### 1.3 Co by nepárový rámec způsobil

Nepárový `begin` by zůstal na zásobníku, další rámce by se stal jeho dětmi a exclusive čas rodiče by se připsal jinému jménu. Nepárový `end` na kořeni by zavřel rámec volajícího. Na `5e54db9` to nenastává, tabulky tím zkreslené nejsou.

## 2. `cpu_probe.gd` (`5e54db9`)

### 2.1 Exclusive a inclusive

Čtení `scripts/cpu_probe.gd:43–62`:

- `_push` (43–47) uloží jméno, čas startu a `nested = 0`.
- `_pop` (49–62): `spent = now − start`; `inner = _nested[last]`. Každý ukončený potomek přičte svůj `spent` do `_nested` rodiče (ř. 58), takže `inner` je součet přímých potomků.
- `_inclusive[name] += spent` (59), `_exclusive[name] += spent − inner` (60). Součet exclusive přes všechny sondy se rovná součtu kořenových rámců, bez dvojího započtení.
- Nulový `spent` je platný; `Time.get_ticks_usec()` je `int64`, přetečení nehrozí.

Slabiny (neovlivňují VI-A, neměnil jsem):

1. **Rekurze se stejným jménem** by u `inclusive` započítala čas vícekrát. Čtení kódu rekurzi v sondovaných funkcích nenaznačuje; automaticky jsem to neověřil.
2. **`_pop` na prázdném zásobníku tiše skončí** (ř. 50). Nepárový `end` na kořeni se tedy neohlásí; hlídá ho jen analyzátor.
3. **`snapshot()` nezahrnuje otevřené rámce**; započtou se až po `end`.
4. **`reset()` uprostřed rámce** by zásobník rozbil. `Probe.reset()` se volá 8× v `experiments/view3d/comparison.gd` (ověřeno grepem), vždy v řídicí smyčce, ne uvnitř sondovaných funkcí.
5. **Vlákna:** zásobník je statický. `ground_shadows.gd` používá `WorkerThreadPool` (ř. 152, 214, 327), ale úlohy volají jen `_project_job` a `rasterize`, bez sond. Sondy jsou v `refresh` (464–474) a `_style` (478–487) na hlavním vlákně.

### 2.2 Gating diagnostiky (`300f47d`, `experiments/view3d/comparison.gd`)

- `Probe.enabled = true` a `Probe.detail_enabled = script_diag` (ř. 846–847) jen pro `people_diagnostic or script_diag`. Ř. 1302–1305: totéž s `config.get("probe")` a `recorder != null`.
- `config.probe` se nastavuje jen ve variantě `probe_on` (ř. 455, `diagnostic: true`).
- `recorder` se vytváří v ř. 1148, pokud není `config["recorder_off"]`.
- `viewport_set_measure_render_time` (měření GPU) se zapíná jen v diagnostických větvích (ř. 843–845, 972–981), ne v běhu plynulosti.
- Vypnutí po okně (ř. 1319–1321) a v `_run_switch_diag` (ř. 1844–1845).
- `_run_post3d_diag` (ř. 1926–1928) nastavuje `enabled` i `detail_enabled` na `true` a volá `reset()`.
- Zdroje požadavku: `experiments/view3d/benchmark.gd` ř. 118 (`--script-diag`), 134–135 (`--post3d-diag`), 146–147 (`BENCH_SCRIPT_DIAG`, `BENCH_POST3D_DIAG`). `tablet_entry.gd` zná `script_diag` a `switch_diag` (ř. 439–440, 586), `post3d_diag` ne.
- `tools/experiment-3d-android.ps1:23` je `[switch]$ScriptDiag` (výchozí vypnuto); předává `script_diag` v požadavku (ř. 172).

### 2.3 Slabina pravidla „`-ScriptDiag` jen z diag větve“

`-ScriptDiag` / `--script-diag` existuje i na auditní větvi `300f47d` (`tools/experiment-3d.ps1:119`, `tools/experiment-3d-android.ps1:23,172`). Per-skriptová `d_begin` jsou jen v `5e54db9`/`53898ca`/`6c565ab`. Spuštění `-ScriptDiag` z `300f47d` tedy zapne hrubé sondy a GPU měření, ale nedodá rozklad po skriptech, bez varování. Pravidlo není vynucené kódem; neměnil jsem.

## 3. Čísla v dokumentech vs JSON

### 3.1 Metoda

`tools/check-bench-docs.py` čte tabulky (sloupce podle hlaviček) a číselné věty v `work/maintenance-vi-a-measurement.md` a `work/maintenance-vi.md` a porovnává je se `work/benchmarks/maintenance-vi-a-pc-2026-12-09.json` a `…-a7-2026-12-09.json`. Shoda: číslo v dokumentu zaokrouhlené na stejný počet desetinných míst jako zdroj, tolerance ±0,5 posledního místa; rozsahy `a–b` se porovnávají s min/max zdroje.

Pokrytí: tabulky 3A–3D, 3D-proc, 4, 6A–6C, kapitoly 3 a 5 (věty a tabulka 5). Mimo pokrytí jsou části bez zdroje v JSON (3.3).

### 3.2 Opravy v dokumentech (jen čísla nebo upřesnění)

| Soubor:řádek | Bylo | Je | Zdroj |
|---|---|---|---|
| `work/maintenance-vi-a-measurement.md:421` (6C) | `1,38–1,42 ms/f` | `1,39–1,42 ms/f` | 2D `_draw` ve 3D: near 1,391, driver_fog 1,416 |
| tamtéž:421 | `~61–67 %` | `~61–68 %` | 1,391/2,291 = 60,7 %; 1,416/2,077 = 68,2 % |
| tamtéž:421 | `draw:train.gd#Node2D` `475–487 µs/f` | `469–487 µs/f` | parking v šesti stress pohledech 469,49 |
| tamtéž:421 | `(vs 871 µs/f v 2D map)` | `(… inkluzivně, včetně vnořeného cargo.draw_character …)` | 871 je `inclusive` (870,76); `exclusive` je 696,48. Srovnání s exkluzivními hodnotami 9–18 µs bylo neplatné |
| `work/maintenance-vi-a-measurement.md` kap. 3C | `~41 skripty volajícími d_begin` | `42 skripty` | `git grep -l 'd_begin('` na `53898ca` vrací 42 |
| `work/maintenance-vi.md` tab. 5, řádek 3 | PC přejezdy `0,40–0,47` | `0,40–0,44 (0,47 varianta B)` | diag běh, 8 stress pohledů bez driver_fog: 0,399–0,439. Horní 0,47 je z 3E (varianta B) |
| tamtéž, řádek 5 (kouř) | A7 `_draw` `0,16–0,27` | `0,16–0,26` | driver_fog 264,52 µs/f |
| tamtéž, řádek 7 (`prepare_pending`) | PC `0,003` | `0,003–0,004` | kandidáti baseline 2,71–3,81 µs/f |

Žádný závěr se těmito opravami nemění (4).

### 3.3 Mimo kontrolu (neověřeno z JSON nebo jiného zdroje v repozitáři)

- **`work/maintenance-vi-a-2d-audit.md`, „Vysvětlení výsledků censu BENCH_2D_DRAWS“** (ř. 226–238): rozsahy `rail_feature` 1 300–2 200 (ř. 230), `smoke` 460–730, `Node2D` bez skriptu 400–630, `road_car` 130–150. JSON VI-A (diag, stress) dává `rail_feature` 1 583–2 380, `smoke` 522–798, `road_car` 139–200. Zdrojový běh census není v repozitáři; **nerozhodl jsem.** Doporučení: odkázat na běh nebo označit jako starší měření.
- **Varianta B (3E, `SmokeVariants="B"`)** v `work/maintenance-vi-a-measurement.md` (ř. 192–199): `RailFeature._draw` 465,3–479,2 µs/f, `Smoke._covered` ~80 % celého `_process`. Doc uvádí měření na `6c565ab`; v JSON jsem je nedohledal. Neověřeno.
- **3F** (`post3d_diag`): ověřeny jen studený build a první odchod z 3D; `apply_shadows`, `resize`, paměť nekontrolovány.
- **3G** (census prvků, `driver_fog` 20 s): nekontrolováno.
- **Kapitola 5**: řádky bez zdroje v JSON (PC smoke 0,33, `VehicleAtlas`/`RoadCar` 0,02–0,06, `RailCrossings._process` 0,05 / ~0,17 odhad, řádky 10–12).
- **Sloupce hitchů** v 3A (`>33,3 / >40 / >50 / >100 ms`): nekontrolováno.

## 4. Mění chyba závěry VI-A?

**Ne.**

- Párování: na žádné cestě ani v žádném diag commitu (`5e54db9`, `53898ca`, `6c565ab`) nevzniká nepárový rámec. Exclusive a inclusive v JSON jsou platné.
- Opravy čísel: největší změna je horní mez přejezdů pro diag běh (0,47 → 0,44, tedy 0,03 ms/f). Ostatní změny jsou řádu setin ms/f nebo µs/f. Varianta B zůstává 0,47.
- Pořadí kandidátů: kontrolováno jen na úrovni čísel tabulky 5 skriptem. Pořadí v textu kapitoly 5 jsem nepřepočítával.
- Režie sond na A7 (3,8–6,0 ms v 3D, nejvyšší `depot` 5,99) je potvrzena.

## 5. Verze `0.22.1` v `project.godot` (jen zjištění, nic neupraveno)

- `project.godot:15` `config/version="0.22.1"`. Hodnota je z commitu `9be025e` („Vláčky 0.27.0“) a od té doby se nezměnila. `CHANGELOG.md:7` má poslední vydání `0.32.0`.
- `export_presets.cfg`: `version/code=6002` a `version/name="0.6.2"` (Android, ř. 32–33), `file_version="0.6.2.0"` a `product_version="0.6.2"` (Windows, ř. 76–77). Linux preset verzi nemá.
- **Pipeline verzi nastavuje v kopii pro sestavení:**
  - Windows `tools/windows.ps1:46, 54–55` (`config/version`, `file_version = $Version.0`, `product_version = $Version`).
  - Android `tools/android.ps1:110–111, 173` (`version/code`, `version/name`, `config/version`).
  - Linux `tools/linux.sh:38–40` (`sed` na kopii `project.godot`).
  - Vstup: `tools/release.ps1:84, 89–91` předává `-Version`; `tools/release-ci.ps1:28` kontroluje formát `x.y.z`; `.github/workflows/build.yml:31` má výchozí `0.0.2` pro ruční běh; `tools/release-ci.ps1:168` ověřuje `versionName`/`versionCode` v APK.
- **Android bez `-Version`** (`tools/android.ps1:62`): verze se bere z `updates/release.json` (`$metadata.version`), ne z `project.godot`. Ke kontrole u vydání; neměnil jsem.

**Závěr:** není to chyba vydání; balíčky z pipeline dostanou verzi z argumentu. Repozitářové hodnoty jsou zastaralé. Běh přímo z checkoutu čte `application/config/version = 0.22.1`. Tuto hodnotu čtou `scripts/diagnostics/crash_reports.gd:87` (`release = "vlacky@…"`) a `scripts/world_uploader.gd:32` (`app_version`). Zda dev build z checkoutu posílá data s verzí, jsem neověřil.

## 6. Otevřené body

1. Census `BENCH_2D_DRAWS` v `maintenance-vi-a-2d-audit.md` (ř. 226–238): zdroj chybí v repozitáři. Odkázat nebo označit jako starší.
2. Varianta B (3E, ř. 192–199): data mimo JSON; ověřit zdroj.
3. 3F, 3G, sloupce hitchů a části kapitoly 5 (viz 3.3).
4. `-ScriptDiag` na čisté větvi: pravidlo jen dokumentační (2.3). Rozhodnutí vedoucího: varování nebo kontrola větve.
5. Verze v `project.godot`, `export_presets.cfg` a `updates/release.json` (Android bez `-Version`) jsou nesladěné; dořešit při vydání na výslovný pokyn uživatele.

## 7. Předání

- Větev: `relay/role-pracovn-agent-uzav-en-metodick-ch-n` (worktree), základ `300f47d`.
- Nové soubory: `work/maintenance-vi-b1-method-closure.md`, `tools/check-probe-pairing.py`, `tools/check-bench-docs.py`.
- Upravené: `work/maintenance-vi-a-measurement.md` (3C, 6C), `work/maintenance-vi.md` (tabulka 5, řádky 3, 5, 7).
- Nic nemergovat (`maintenance/vi-a-diag-probes` je DO NOT MERGE).

Reprodukce (výstupy do `%TEMP%`, ne do repozitáře):

```
git archive 5e54db9 scripts experiments | tar -x -C "<TEMP>/vlacky-probe/diag"
python -I tools/check-probe-pairing.py "<TEMP>/vlacky-probe/diag"
python -I tools/check-bench-docs.py .
```
