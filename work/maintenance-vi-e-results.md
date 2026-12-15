# Maintenance VI-E: zkrácené závěrečné benchmarky (A/B 0.32.0 vs produkce VI)

- **Datum:** 2026-12-10
- **Výchozí revize:** `f4b07dc` (`main` po VI-B2/E5/VI-C), větev `maintenance/vi-e-final-benchmarks`
- **Rameno A (0.32.0):** `-PerfFixes O1+O2` (stav před VI-B1)
- **Rameno B (produkce):** bez `-PerfFixes`, tj. `O1+O2+B1A+B1B+B1C+B1D`
- **JSON:** [benchmarks/maintenance-vi-e-final-a7-2026-12-10.json](benchmarks/maintenance-vi-e-final-a7-2026-12-10.json)
- **Stav:** A7 hotová (9 běhů), **Moto G73 nezměřen** (nebyl připojený).

## 1. Co a jak se měřilo

Jedno APK z `f4b07dc` pro obě ramena (`cz.vlacky.hra.benchmark`, `-KeepInstalled`, balíček ponechán nainstalovaný, běžné hry ani uživatelských světů se měření nedotklo). Všechny A/B běhy `-FrameGuard off`, žádná diagnostika (`-ScriptDiag`, `-HitchGameplay`, `-SwitchDiag`, `-Post3dDiag` vypnuté), mezi běhy 20 s pauza. Okno **30 s na pohled, ustálená část od 10 s** (`-MeasureSeconds 30 -SteadyFromSeconds 10`).

**Drobná úprava harnesse (nutná pro okno 30/10):** Android skript dřív `-MeasureSeconds` u gameplay/scénářů odmítal a `tablet_entry.gd` scénářům vynucoval 8 s. Nyní request `seconds` přebije výchozí okno profilu (`experiments/view3d/tablet_entry.gd`, `tools/experiment-3d-android.ps1`). `scripts/` beze změny; obě ramena sdílí stejné APK, takže srovnání zůstává kauzální. Naměřená délka okna je v JSONu (`measured_seconds` 30,0–30,1 s).

## 2. Zařízení a teploty

| Zařízení | Připojení | Teplota baterie před/po běhu | Poznámka |
|---|---|---|---|
| Galaxy Tab A7 `<A7 serial>` (SM-T500, 1280×768) | USB, `adb devices` na začátku i na konci | 25,5 → 27,5 °C | 9 běhů |
| Moto G73 `<G73 serial>` | **nepřipojeno** (na začátku ani na konci `adb devices` nevidí) | – | omezení, neměřeno |

## 3. Příkazy (A7, zkráceně)

```powershell
# A = O1+O2, B = bez -PerfFixes (produkce); scénáře s -Fixture stress
.\tools\experiment-3d-android.ps1 -Device <A7 serial> -KeepInstalled -Fixture stress `
    -Profile gameplay -PeopleViews map,near,cab -PerfFixes 'O1+O2' -FrameGuard off `
    -MeasureSeconds 30 -SteadyFromSeconds 10 -TimeoutSeconds 900      # stress A, stejně B
.\tools\experiment-3d-android.ps1 ... -Scenario S2 -PeopleViews map,near ...   # S2 A, S2 B
.\tools\experiment-3d-android.ps1 ... -Scenario S2 -PeopleViews near ...        # S2 B, S2 A
.\tools\experiment-3d-android.ps1 ... -Scenario S3 -PeopleViews near ...        # S3 A, S3 B
.\tools\experiment-3d-android.ps1 ... -Scenario S2 -PeopleViews near -FrameGuard on ...  # produkce
```

Pořadí: `stress` A, B; S2 `map+near` A, B; S2 `near` B, A (ABBA pro `near`); S3 `near` A, B; S2 `near` B s guardem. Teplota před/po každém běhu v JSONu u každého záznamu.

## 4. Kontrola ramen

| Běh | `perf_fixes` (JSON) | guard / level | render_size | scale |
|---|---|---|---|---|
| A (S2, S3) | `O1+O2` | off / 0 | 1280×768 | 1,0 |
| B (S2, S3) | `O1+O2+B1A+B1B+B1C+B1D` | off / 0 | 1280×768 | 1,0 |
| B produkce | `O1+O2+B1A+B1B+B1C+B1D` | on / 2 | 896×538 | 1,0 |

Obě ramena mají v `off` sérii **shodné rozlišení i scale** pro každý pohled, takže srovnání je platné. Guard v produkčním běhu rozlišení snížil (1280×768 → 896×538, level 2). U `stress` (bez activity řádku) je rozlišení v `viewport_3d` výsledků a mezi rameny se shoduje: `map` a `near` 1280×768, `cab` 1600×960.

## 5. Výsledky (A7, P95 limit ≤ 40 ms)

Hodnoty jsou ms; `steady` = od 10 s. `main` = průměr `main_update` (celé okno / ustáleně).

### 5.1 `stress` (bez hřišť, loděk a lamp) – A vs B

| Pohled | Ruka | P50 | P95 | P99 | main | P95 steady | main steady | worst |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| map (2D) | A | 27,73 | 34,12 | 40,84 | 19,76 | 32,70 | 18,97 | 203,3 |
| map (2D) | B | 27,94 | 33,62 | 37,39 | 19,58 | 32,35 | 18,93 | 204,9 |
| near | A | 38,50 | 43,66 | 52,86 | 31,84 | 42,62 | 31,55 | 95,6 |
| near | B | 37,48 | 42,06 | 49,89 | 30,54 | 40,85 | 30,34 | 84,5 |
| cab | A | 38,41 | 48,77 | 56,64 | 32,58 | 43,71 | 31,99 | 95,4 |
| cab | B | 37,17 | 44,23 | 55,74 | 31,04 | 41,73 | 30,65 | 86,8 |

### 5.2 S2 – šest hřišť

| Pohled | Ruka | P50 | P95 | P99 | main | P95 steady | main steady | worst |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| map (2D) | A | 28,28 | 70,54 | 77,76 | 27,60 | 58,79 | 21,12 | 238,0 |
| map (2D) | B | 28,78 | 70,71 | 76,76 | 27,93 | 60,30 | 21,38 | 237,0 |
| near | A (2 běhy) | 41,05 | 81,85 | 89,4 | 42,42 | 72,23 | 35,22 | 122,8 / 125,9 |
| near | B (2 běhy, guard off) | 38,62 | 48,89 | 55,9 | 32,25 | 42,11 | 31,40 | 85,8 / 86,2 |
| near | B produkce (guard on) | 38,33 | 44,66 | 53,84 | 31,71 | 41,96 | 31,04 | 86,8 |

Jednotlivé běhy `near`: A 41,66/82,06 a 40,44/81,63; B 38,55/52,76 (pohled po `map`, čili včetně přechodu 2D→3D) a 38,68/45,01. Ustálené hodnoty se mezi běhy kryjí (A 72,7/71,8; B 42,0/42,2), rozdíl celého okna je transient.

### 5.3 S3 – čtyři plující loďky (`near`)

| Ruka | P50 | P95 | P99 | main | P95 steady | main steady | worst |
|---|---:|---:|---:|---:|---:|---:|---:|
| A | 40,58 | 56,64 | 61,13 | 35,49 | 44,35 | 33,71 | 93,0 |
| B | 38,48 | 43,47 | 53,88 | 31,63 | 41,49 | 31,25 | 85,5 |

### 5.4 Rozdíl B − A

| Svět / pohled | ΔP50 | ΔP95 (celé okno) | ΔP95 steady | Δmain (steady) |
|---|---:|---:|---:|---:|
| `stress` map | +0,2 | −0,5 | −0,4 | ±0,0 |
| `stress` near | −1,0 | −1,6 | −1,8 | −1,2 |
| `stress` cab | −1,2 | −4,5 | −2,0 | −1,3 |
| S2 map (2D) | +0,5 | +0,2 | +1,5 | +0,3 |
| S2 near | −2,4 | **−33,0** | **−30,1** | −3,8 |
| S3 near | −2,1 | −13,2 | −2,9 | −2,5 |

## 6. Ověření aktivity

| Scénář | Důkaz (JSON `activity.counters`) |
|---|---|
| S2 `near`/`map` | 6 hřišť aktivních (`playground_active_samples` 77–106 ze ~250), `swing_motion` 29,9–30,1 rad, `carousel_motion` 21,5–21,7 rad, `slide_progress` 0,96–1,0, `ok = true` |
| S3 `near` | `boats_moved` = 4, ujetá vzdálenost loděk 570,1 + 622,5 + 570,1 + 622,5 = **2 385 jednotek**, `boat_sailing_samples` 1 008–1 040, `ok = true` |
| `stress` | `car_distance_world` 46 759–51 002, `train_distance_world` 9 639–9 897 (na pohled, 30 s), `cars` 32, `trains` 5, `tracks` 9 |

Všechny scénářové běhy prošly kontrolou `activity.ok` (skript by jinak skončil chybou) a shodou `perf_fixes`.

## 7. Paměť

- **Video paměť (scénářová `BENCH_3D_ACTIVITY`):** 128,6 → 129,0 MB (S2 B `near`), 130,6 → 131,0 MB (S2 B `map`), 132,9 → 133,3 MB (S2 A `near`), 138,1 → 138,5 MB (S3 A), 140,0 → 140,5 MB (S3 B). Přírůstek ≤ 0,4 MB za 30 s, mezi rameny bez rozdílu.
- **`MEMORY_STATIC`:** na Androidu 0 (známé, nevypovídá).
- **`stress`:** běžný gameplay profil neposílá `BENCH_3D_ACTIVITY`, takže video/static pro `stress` nejsou k dispozici; počet objektů (32 aut, 5 vlaků, 9 kolejí) je v JSONu.
- **Nejhorší snímek:** `map` 203–238 ms (studený vstup do pohledu), `near` A 123–126 ms vs B 84–86 ms; ustálená část tyto snímky neobsahuje.

## 8. Závěr

- **Bez regrese.** B není v žádném pohledu ani scénáři horší než A mimo rozptyl (největší kladný rozdíl +1,5 ms P95 steady na 2D mapě S2, tedy šum; 2D kresba B1 neovlivňuje).
- **Světy s hřišti (S2):** zlepšení je v ocasu – P95 `near` 81,9 → 48,9 ms (celé okno) a 72,2 → 42,1 ms (ustáleně), `main_update` 42,4 → 32,3 ms. P50 se mění málo (−2,4 ms); A stráví větší díl času v pomalých snímcích, které B1A odstraní.
- **Světy s loďkami (S3):** P95 `near` 56,6 → 43,5 ms (ustáleně 44,4 → 41,5), `main` −3,9 ms.
- **Obyčejný `stress`:** malé zlepšení (`near` P95 −1,6, `cab` −4,5 ms), 2D `map` beze změny. Potvrzuje VI-B1/E5: **3D `near`/`cab` na A7 zůstává na hraně až nad limitem 40 ms** (B `near` 42,1 ms, `cab` 44,2 ms), zbytek je simulace a `view.sync`.
- **Dopad na 2D mapu:** žádný – S2 `map` je v obou ramenech shodná (P50 ~28 ms, P95 ~70 ms). Vysoký P95 mapy je vlastnost 2D kresby světa s šesti hřišti, ne VI-B1.
- **Produkční frame guard** (`on`, 896×538) P95 v S2 `near` nesrazil (44,7 ms) – v tomto scénáři je limit daný simulací, ne rozlišením.

## 9. Omezení a neověřené body

- **Moto G73 nezměřen** – nebyl připojený (USB ani bezdrátově) na začátku ani na konci; limit 33,3 ms pro telefon zůstává neověřený.
- **`stress` A/B jen jednou, v pořadí A→B** (ne ABBA); S2 `near` a S3 `near` mají ABBA/AB dle zadání.
- **Spread u S2 `near` B:** 45,0 vs 52,8 ms v celém okně (transient po `map`), ustálené hodnoty shodné. Opakování nebylo potřeba, protože B je i v horším běhu lepší než A.
- **Jiná fixtura než VI-B1 finální A7:** zde `-Fixture stress` (kanonická pro S2/S3), VI-B1 použil `regular`; proto se P50 v S2 `near` neposouvá 78→40 jako v VI-B1, ale hlavně ocas. Mezifikové srovnání není 1:1.
- **Harness:** APK se od `f4b07dc` liší jen plumbingem okna (`seconds`/`steady_from`) v `experiments/` a `tools/`; `scripts/` beze změny. Bez této úpravy by scénáře běžely 8 s bez ustálené části.
- **Paměť u `stress`** není k dispozici (profil neposílá activity řádek); na Androidu je `MEMORY_STATIC` vždy 0.
- **PC** v této etapě neměřeno (mimo zadání), **žádné opakování** – nebyl důvod k podezření na regresi.
