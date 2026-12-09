# Maintenance VI-B2-A: kouř a pára ve 2D (experiment E3)

**Stav: zamítnuto, produkční kód nezměněn (stav po VI-B1). Experimentální implementace a přepínače (`B2B`, `K1*`) jsou jen ve větvi `archive/vi-b2-experiments` @ `962b3aa`; příkazy v dokumentu s těmito přepínači fungují jen tam.**

- **Datum:** 2026-12-09
- **Větev:** `relay/jsi-pracovn-agent-v-repozit-i-vl-ky-godo-4`
- **Základ:** `3946a08` (`maintenance/vi-b2-rendering-optimization`, VI-A + VI-B1); měřicí běhy na pracovním stromu, finální revize po odstranění vypnutých sond `0ba383d`
- **Stav:** PC měření a vizuální arch hotové. Produkce zůstává **A** (bez potlačení); kandidát B/C/D je na PC v rozptylu; **uživatel kandidáta uzavřel jako zamítnutý** (bez měření na A7). Přepínače, čítače a test brány jsou jen v `archive/vi-b2-experiments`.

## 1. Cíl

Změřit skutečnou cenu **produkční varianty B** 2D kouře (`world._smoke`) při 3D pohledu a rozhodnout, zda a jak ji potlačit. 2D `Smoke` nemá čtenáře v simulaci ani ve 3D; 3D má vlastní `ChimneySmoke`. Cílem není vypínat 3D kouř ani páru a nezasahovat do simulace.

Kandidáti (benchmark-only přepínače `K1DRAW`, `K1UPD`, `K1REBUILD`):

| Rameno | Co dělá |
|---|---|
| **A** | současný produkční stav – žádné potlačení (jen O1+O2+B1A–B1D) |
| **B** | `K1DRAW`: `Smoke._draw` skončí, když je 2D plátno ořezané (`canvas_cull_mask & visibility_layer == 0`) |
| **C** | `K1DRAW+K1UPD`: navíc se ve 3D zastaví spawn, `_covered` a stárnutí obláčků; pool zůstane zmrazený |
| **D** | `K1DRAW+K1UPD+K1REBUILD`: C + levná obnova při návratu do 2D (vyčistit pool a předehřát obláčky obydlených komínů a stojících lokomotiv s náhodným věkem a driftem; jedoucí lokomotivy se nasadí přirozeně) |

## 2. Příčina a oprava harnesse

`experiments/view3d/comparison.gd` nastavoval u každého případu s konfigurací `SmokeVariants.set_current(environment.get("smoke_variant", "baseline"))`. Tím se všechny scénáře S1–S4 a další konfigurované případy měřily s **baseline** kouřem, ne s produkční variantou B; VI-A na to upozorňuje v `work/maintenance-vi.md` (řádek ~120). Oprava: varianta se mění jen když ji případ výslovně uvede (`environment.has("smoke_variant")`), jinak zůstává produkční B. `all_seasons` se nadále resetuje na `false` a na konci běhu se vrací B.

## 3. Scénář S5

Nový scénář S5 stojí na stejném snapshotu `stress` jako S1–S4. Obydlí **všechny domky** snapshotu (12) jedním rezidentem (bez animace, rovnou uvnitř) a použije **5 jedoucích lokomotiv** fixtury. Případy S5 nastaví zimu, prosinec a Vánoce, takže komíny skutečně kouří; lokomotivní pára je celoroční.

Ověření aktivity v reportu (`scenario_activity.gd`): počet obydlených domků, ujetá vzdálenost lokomotiv, počet vzniklých obláčků z komínů a z lokomotiv, živé obláččky na konci, volání `_covered`, překreslení a `in_3d`. Neplatný scénář je chyba jako u S1–S4. U ramen C/D se ve 3D naopak ověří, že **žádný obláček nevznikl**. *Pozn. po uzavření:* ponechaný harness v `main` ověřuje S5 už jen přes maximum živých obláčků (`world._smoke._live_clouds`, 10 Hz), obydlené domky a ujetou vzdálenost lokomotiv; počty podle zdroje, `_covered` a překreslení jsou jen v archivní větvi. Kouř z komínů se tak samostatně neověřuje (pára lokomotiv stačí na `ok`).

## 4. Metodika PC měření

- Inspiron 16 Plus 7630, RTX 4060 Laptop, Windows, `gl_compatibility`, 1280×720, VSync vypnutý (`-Uncapped`), produkční `RenderOptions`, LOD zapnutý.
- S5, redukované pohledy `map`, `near`, `cab`; 8 s na pohled, čerstvý svět pro každý pohled.
- ABBA-podobně: A, B, C, D, D, C, B, A (dva běhy na rameno), vždy stejné rozlišení a stejný počet objektů.
- Diagnostika `-ScriptDiag` v samostatných bězích (jaro/léto/podzim/zima/zima+Vánoce a léto s `all_seasons`), sezóna přes `BENCH_SCENARIO_SEASON`, `BENCH_SCENARIO_CHRISTMAS`, `BENCH_SCENARIO_ALL_SEASONS`.
- `switch_diag` rozšířený o scénář S5 (12 obydlených domků) měří teplý 2D→3D→2D cyklus a cenu obnovy D v `set_mode` i první snímek po návratu.
- Před každým Godot během byl vytvořen `%TEMP%\vlacky-bench-lock`. Přes zámek se část běhů (A1, B1, částečně B2/B3) potkala s cizí zátěží; ty jsou označené a vyřazené, rozhodují čisté běhy A2–A4, B4, C1/C2 a D1/D2.

## 5. Výsledky

### 5.1 Ověření produkční varianty a aktivity (S5, rameno A, 1 běh)

Report z běhu `-Scenario S5 -PeopleViews map,near,cab -PerfFixes O1+O2+B1A+B1B+B1C+B1D`:

| Pohled | varianta | obydlené domky | Vánoce | vzniklé obláčky (komíny + lokomotivy) | živé na konci | `_covered` volání | překreslení |
|---|---|---:|---|---:|---:|---:|---:|
| `map` (2D) | B | 12 | ano | 138 (87 + 51) | 57 | 3 467 | 769 |
| `near` (3D) | B | 12 | ano | 139 (88 + 51) | 57 | 2 998 | 663 |
| `cab` (3D) | B | 12 | ano | 137 (87 + 50) | 59 | 2 842 | 621 |

Ujetá vzdálenost lokomotiv 2 752,9 jednotek, aktivita `ok:true` ve všech pohledech (čistý běh A2). Tím je potvrzeno, že se měří produkční varianta **B**, ne baseline (oprava harnesse v kap. 2).

### 5.2 Vlastní cena funkcí (diagnostika A, `-ScriptDiag`, µs/snímek)

Hodnoty jsou `exclusive_ms / frames` z `CpuProbe` (horní odhad, sondy mají režii); `process` je inkluzivní součet dětí. Zimní Vánoce = svět S5 s komíny i lokomotivami, jaro = jen lokomotivní pára.

| Funkce | `map` 2D vánoce | `near` 3D vánoce | `cab` 3D vánoce | `near` 3D jaro |
|---|---:|---:|---:|---:|
| `Smoke._process` (inkl.) | 458 | 455 | 473 | 353 |
| z toho `_covered` | 282 | 280 | 291 | 278 |
| z toho `_chimneys` | 65 | 64 | 66 | 0 (early return) |
| z toho `_locomotives` (exkl.) | 30 | 29 | 31 | 31 |
| z toho `_advance_clouds` | 61 | 60 | 62 | 36 |
| `Smoke._process` (exkl.) | 21 | 21 | 22 | 15 |
| `Smoke._draw` | 226 | 172 | 175 | 76 |

`_covered` je nejdražší část: pro každou lokomotivu projde všechny `world._features`; v S5 ~2 700–3 400 volání za 8 s. `_draw` roste s počtem živých obláčků (56 v Vánocích vs jednotky v jaru). Potenciál C/D je ~0,63 ms/snímek ve 3D (process + draw), B jen ~0,17 ms/snímek.

### 5.3 Sezónní rozdělení zdrojů (diagnostika, `map`, vzniklé obláčky)

| Režim | komíny | lokomotivy | živé na konci |
|---|---:|---:|---:|
| jaro | 0 | 51 | 9 |
| léto | 0 | 51 | 9 |
| podzim | 0 | 51 | 8 |
| zima bez Vánoc | 0 | 50 | 8 |
| zima + Vánoce | 85 | 50 | 52 |
| léto + `all_seasons` | 87 | 52 | 56 |

Komíny kouří jen ve Vánocích (nebo s benchmarkovým `all_seasons`); lokomotivní pára je celoroční. To odpovídá `_smoking()` v `smoke.gd`.

### 5.4 A/B/C/D PC

PC (RTX 4060, 1280×720, `-Uncapped`), S5, 8 s na pohled. Tabulka jsou **čisté běhy**: medián [min–max] ze 3 běhů A (A2–A4) a 2 běhů C/D; B má jen jeden čistý běh (B4). B1 byl silně zatížený cizím procesem a A1 měl zatížený `map`; oba jsou vyřazené (viz 5.4a). `main` = průměr `main_update` za běh.

| Rameno | `map` P50 | `near` P50 | `near` P95 | `near` main | `cab` P50 | `cab` P95 | `cab` main |
|---|---:|---:|---:|---:|---:|---:|---:|
| **A** (bez potlačení) | 10,17 [9,77–11,14] | 12,18 [11,85–12,53] | 14,10 [13,66–14,34] | 9,64 [9,37–9,91] | 11,72 [11,51–12,25] | 14,51 [13,68–20,32] | 10,04 [9,45–10,35] |
| **B** (jen `_draw`) | 9,77 | 12,12 | 16,21 | 9,86 | 12,73 | 14,71 | 10,29 |
| **C** (`_draw` + update) | 10,12 [9,30–10,93] | 11,67 [11,25–12,09] | 13,89 [13,02–14,76] | 9,10 [8,73–9,47] | 12,13 [10,91–13,35] | 15,06 [13,48–16,65] | 9,81 [8,99–10,63] |
| **D** (C + obnova) | 10,11 [9,67–10,56] | 12,31 [11,51–13,12] | 15,98 [12,83–19,14] | 9,79 [8,90–10,67] | 11,94 [11,57–12,30] | 17,07 [14,68–19,45] | 10,00 [10,00–10,01] |

Rozdíly: A→C `near` −0,51 ms, `cab` +0,41 ms; A→D `near` +0,13 ms, `cab` +0,22 ms; B proti A `near` −0,06 ms, `cab` +1,01 ms. **Rozdíly ve prospěch C/D jsou menší než rozpětí čistých běhů** (0,7–2,4 ms); jediný větší rozdíl je B `cab` +1,01 ms, tedy ve směru zhoršení a jen proti jednomu čistému běhu B. `map` (2D, brána neaktivní) je ve všech ramenech stejná. P99/max jsou 13–25 ms a obsahují známé GPU stally; nerozhodují. Paměť `video_memory_bytes` 94–134 MB bez systematického rozdílu A–D.

#### 5.4a Vyřazené běhy

- **A1:** `map` P50 34,2 ms, `main` 24,0 ms (cizí zátěž); `near`/`cab` byly normální, ale pro tabulku je nepoužívám.
- **B1:** `near` P50 50,4 ms, `cab` 40,2 ms, `main` 34–44,8 ms; celý běh zatížený.
- **B2/B3:** `near` mělo 547/538 snímků a P95 20,4/22,1 ms (částečné zatížení); `cab` B3 a `map` B2/B3 jsou použitelné, ale pro konzistenci beru jen B4.
- **A0:** první ověřovací běh S5 (aktivita v kap. 5.1), ne součást ABBA.

### 5.5 Přepnutí a cena obnovy D

`switch_diag` se scénářem S5 (12 obydlených domků), teplý 3D→2D cyklus; set_mode zahrnuje i obnovu D:

| Rameno | set_mode (cyklus 2/3) | první snímek | culled smoke | živé před/po návratu |
|---|---:|---:|---:|---|
| A | 2,95–4,32 ms | 23,8–38,0 ms | 0 | 47/47, 72/72, 60/60 (bez změny) |
| B | 2,89–3,02 ms | 23,5–25,0 ms | 1 | bez změny |
| C | 3,00–3,42 ms | 23,9–26,4 ms | 1 | 15/15, 17/17, 24/24 (zmrazené) |
| D | 3,55–4,34 ms | 25,2–30,8 ms | 1 | 19/24, 28/24, 27/28 (předehřáté) |

D tedy stojí **~0,5–1,3 ms** v `set_mode` (a stejně málo v prvním snímku); první cyklus po studeném vstupu je 27–37 ms u všech ramen (cab picker, známé z VI-A). Vizuální arch s menší scénou naměřil set_mode A 0,75 ms, C 0,81 ms, D 1,52 ms; D je konzistentně dražší jen o ~0,7 ms.

### 5.6 Vizuální arch

`tools/b2-smoke-contact-sheet.ps1` vyrenderoval skutečný svět (3 obydlené domky, stojící lokomotiva, zima + Vánoce) ve čtyřech variantách a šesti časech po návratu. Výstup: **`%TEMP%\vlacky-vi-b2-smoke\smoke-contact-sheet.png`**, jednotlivé snímky `smoke-{ref,a,c,d}-t*.png` a `smoke-visual-report.txt`.

| Varianta | živé obláčky v čase 0 / 0,25 / 0,5 / 1 / 2 / 3 s | `set_mode` | první snímek | skrytý kouř vs REF |
|---|---|---|---:|---:|---:|
| REF (2D bez 3D) | 9 / 10 / 10 / 11 / 13 / 13 | – | – | – |
| A (bez potlačení) | 14 / 14 / 14 / 13 / 13 / 12 | 0,75 ms | 16,58 ms | 0 px |
| C (zmrazené) | 9 / 10 / 10 / 11 / 13 / 12 | 0,81 ms | 16,49 ms | 0 px |
| D (předehřáté) | 7 / 8 / 8 / 10 / 14 / 15 | 1,52 ms | 16,52 ms | 0 px |

Pixelová shoda mimo kouř je **0 změněných pixelů** ve všech variantách, takže se nic jiného neposunulo. V tomto krátkém 2s testu C navazuje přesně na stav před vstupem do 3D a jeho sekvence kopíruje REF; D začíná s menším počtem předehřátých obláčků a do ~2 s REF dožene. A je po návratu o 2 s napřed (během 3D stárnul). Delší 3D návštěva by u C ukázala starší zmrazený stav; to je rozhodovací bod pro uživatele, pokud se varianta bude někdy zapínat.

### 5.7 Rozptyl a závěr měření

Deterministická diagnostika (`-ScriptDiag`) ukazuje reálnou cenu ~0,63 ms/snímek ve 3D Vánocích (0,46 `_process` + 0,17 `_draw`). Na PC se ale tato úspora **neprojeví mimo rozptyl** kolísání snímků: RTX 4060 je v těchto pohledech limitovaná jinde (GPU/render phase, rozptyl 0,5–2,4 ms), takže A/C/D rozdíly P50/P95/main jsou v šumu. Samotné B (jen kresba) je ještě menší (~0,17 ms) a také v šumu.

### 5.8 Regrese `stress` a `regular` (bez S5)

Produkce A, stejné PC, 8 s na pohled; P50 / P95 ms:

| Fixture | 2d | overview | cab | driver | bus |
|---|---|---|---|---|---|
| `stress` | 9,74 / 11,59 | 10,80 / 12,33 | 10,79 / 12,08 | 11,20 / 13,56 | 11,29 / 14,66 |
| `regular` | 5,89 / 8,62 | 5,91 / 7,59 | 6,03 / 7,10 | 6,48 / 7,77 | 5,86 / 6,87 |

Vše pod limitem PC P95 ≤ 33,3 ms; proti VI-B1 se neprojevil systematický rozdíl (jiný profil pohledů, takže čísla nejsou 1:1).

### 5.9 Ověření

- `tests/run.ps1 -Suite view`: 2089 kontrol, 0 selhání (zahrnuje nový test brány).
- `tests/run.ps1 -Profile Full` na finální revizi: **7308 kontrol, 0 selhání, 105,49 s**.
- Vizuální arch: `smoke-contact-sheet.png` + report, 0px rozdíl mimo kouř.
- PC regrese `stress`/`regular` výše; A7/G73 neověřeno.

## 6. Rozhodnutí

**Na PC se přínos A/B/C/D neprojevil mimo rozptyl měření. Produkční chování zůstává A (žádné potlačení 2D kouře); kandidát je pro PC uzavřen a jen zdokumentován.** To je v souladu se zadáním: pokud je přínos v rozptylu, kandidát se nezavádí.

- Produkční výchozí hodnoty `Smoke.skip_culled_draws`, `skip_culled_updates`, `rebuild_after_cull` zůstávají `false`; `PerfFixes.reset()` je tedy A. Chování hry se nemění.
- Benchmark-only přepínače `K1DRAW`, `K1UPD`, `K1REBUILD`, test brány a vizuální arch zůstávají v `experiments/`/`tests/` pro navazující **A7 měření**, které v této fázi neběželo. Příkazy jsou v kap. 8; skripty je přijímají.
- *(Překonáno rozhodnutím uživatele: kandidát zamítnut.)* Pokud A7 (CPU-bound) potvrdí přínos, doporučuji **C** jako nejjednodušší variantu: vizuální arch v krátkém 2s testu ukazuje, že C navazuje na stav před 3D a kopíruje REF; D startuje s méně obláčky a do ~2 s je dožene, ale stojí ~0,7–1,3 ms při návratu. Pro delší 3D návštěvy je D bezpečnější (žádný starý zmrazený stav). Rozhodnutí C vs D patří uživateli podle archu.
- `CHANGELOG.md` se nemění: pro hráče není poznatelný rozdíl (produkce A).

**Poznámka k riziku:** deterministická cena 0,63 ms/snímek je reálná, i když se na PC neprojeví. Na tabletu, kde je snímek CPU-bound, může být viditelná; to je přesně důvod, proč zůstávají přepínače a S5 připravené.

## 7. Rizika a neověřené body

- Android (Galaxy Tab A7, Moto G73) v této fázi **nebyl měřen**; příkazy jsou níže. To je rozhodující otevřený bod: PC je v těchto pohledech GPU-bound, tablet je CPU-bound.
- S5 je záměrně hustý vánoční svět (12 domků), ne typický svět; produkční přínos závisí na počtu obydlených domků a lokomotiv.
- Čistý běh B je jen jeden (B4); B1/B2/B3 byly částečně zatížené. Rozdíl B proti A je proto méně jistý než C/D, ale B je i teoreticky nejmenší (~0,17 ms).
- Vizuální arch testuje 2s 3D návštěvu; delší návštěva u C by ukázala starší zmrazený stav. D je pro dlouhé návštěvy bezpečnější.
- PC šum a občasný GPU stall ~500 ms (známé z VI-A/B1); rozhoduje P50/P95, P99/max jen doplňkově. Běhy A1/B1/B2/B3 jsou proto vyřazené nebo označené.
- Inaktivní brána v `smoke.gd` a `view_mode.gd` zůstává pro A7; produkční výchozí hodnoty jsou `false`. Pokud se A7 nebude měřit, lze kód před mergem odstranit.

## 8. Příkazy

### PC – A/B

```powershell
# z kořene worktree
$base = 'O1+O2+B1A+B1B+B1C+B1D'
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S5 -PeopleViews map,near,cab `
    -PerfFixes $base -Uncapped -SwitchDiag -TimeoutSeconds 900
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S5 -PeopleViews map,near,cab `
    -PerfFixes "$base+K1DRAW" -Uncapped -SwitchDiag -TimeoutSeconds 900
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S5 -PeopleViews map,near,cab `
    -PerfFixes "$base+K1DRAW+K1UPD" -Uncapped -SwitchDiag -TimeoutSeconds 900
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S5 -PeopleViews map,near,cab `
    -PerfFixes "$base+K1DRAW+K1UPD+K1REBUILD" -Uncapped -SwitchDiag -TimeoutSeconds 900
```

### PC – sezónní diagnostika

```powershell
$env:BENCH_SCENARIO_SEASON = 'summer'; $env:BENCH_SCENARIO_CHRISTMAS = '0'
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S5 -PeopleViews map,near,cab `
    -PerfFixes 'O1+O2+B1A+B1B+B1C+B1D' -Uncapped -ScriptDiag -TimeoutSeconds 900
Remove-Item Env:BENCH_SCENARIO_SEASON, Env:BENCH_SCENARIO_CHRISTMAS
```

### Vizuální arch

```powershell
.\tools\b2-smoke-contact-sheet.ps1
# výstup: %TEMP%\vlacky-vi-b2-smoke\smoke-contact-sheet.png
```

### Android – příprava (nespouštěno)

```powershell
# A7: R9TR30LB53J, Moto G73: 100.80.203.28:<port> z bezdrátového ladění
$base = 'O1+O2+B1A+B1B+B1C+B1D'
# A (produkce), C a D pro rozhodnutí; vždy -KeepInstalled a -Device
.\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled `
    -Fixture stress -Scenario S5 -PerfFixes $base -TimeoutSeconds 900
.\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $apk -ReuseInstalled `
    -Fixture stress -Scenario S5 -PerfFixes "$base+K1DRAW+K1UPD" -TimeoutSeconds 900
.\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $apk -ReuseInstalled `
    -Fixture stress -Scenario S5 -PerfFixes "$base+K1DRAW+K1UPD+K1REBUILD" -TimeoutSeconds 900
```

`-PerfFixes` i `-Scenario S5` prošly rozšířeným `ValidatePattern`/`ValidateSet`; APK se v této fázi nesestavovalo ani nespouštělo.

## 9. Zdroje

- [maintenance-vi-a-2d-audit.md](maintenance-vi-a-2d-audit.md), kap. A2.5
- [maintenance-vi-b1-results.md](maintenance-vi-b1-results.md), [maintenance-vi-b1-benchmarks.md](maintenance-vi-b1-benchmarks.md)
- JSON: `work/benchmarks/maintenance-vi-b2-smoke-pc-2026-12-09.json`
