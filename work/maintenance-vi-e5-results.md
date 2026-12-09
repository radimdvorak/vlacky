# Maintenance VI – E5: atribuce nejpomalejších snímků (výsledky)

Stav: **M0 (PC) i M1 (Galaxy Tab A7) hotové, včetně kontrolního běhu M1 bez sond. Žádná produkční změna; `scripts/` beze změny. Další běhy se podle zadání nespouštěly.** Data: [M0 PC JSON](benchmarks/maintenance-vi-e5-m0-pc-2026-12-09.json), [M1 A7 JSON](benchmarks/maintenance-vi-e5-a7-2026-12-09.json).

## 1. Harness

Jen `experiments/` a `tools/`:

- `experiments/view3d/hitch_recorder.gd`: nové sloupce z rozdílů `CpuProbe` – podsondy `view.environment/boats/payloads/gates/depots/playgrounds/gardens/switches`, `traffic.grid_build`, `traffic.advance`, čítač `traffic.substeps`, delta předaná dopravě, `OBJECT_COUNT`/`OBJECT_NODE_COUNT`, změna `guard`, zbytek `update_ms − Σ pěti hlavních sond`. Recorder ukládá každý pomalý snímek do plochého seznamu `slow` a počítá mediány všech sond z celého okna (ne jen z pomalých snímků). Režie recorderu je v `recorder_us_per_frame`.
- Profil `hitch_gameplay`: běžné realtime měření fixtury `stress` (bez `-WorldFile`), živý provoz, pohledy `near` a `cab`; okno a prahy jsou parametry (`-MeasureSeconds`, `-HitchThreshold`, `-HitchMinorThreshold`, `-HitchViews`). PC i Android.
- `-HitchNoProbes`: recorder bez `CpuProbe`; měří jen frame/update/render/before/draw_wait, objekty, builds a guard. Podkroky dopravy odvodí ze skutečné `traffic_delta_ms` (`get_process_delta_time`) vzorcem `RoadTraffic.run_frame/step`; sloupec `traffic_substeps` je pak `derived`, ne skutečný čítač.
- `tools/hitch-summary.ps1`: třídy H1/H1n/H2/H3/H4/H5 zvlášť pro primární a následné pomalé snímky, catch-up, histogram rozestupů, perioda, tři nejhorší snímky s rozpadem; `-FromSeconds` umožní stejný běh vyhodnotit bez úvodního transientu (mediány zůstávají z celého okna).

Příkazy:

```powershell
# PC M0 – s recorderem a sondami
tools/experiment-3d.ps1 -Fixture stress -Benchmark -HitchGameplay -HitchThreshold 25 -HitchViews near -HitchSeconds 60

# PC M0 – bez sond (stejný svět a pohled)
tools/experiment-3d.ps1 -Fixture stress -Benchmark -Gameplay -PeopleViews near -MeasureSeconds 60

# A7 M1
tools/experiment-3d-android.ps1 -Fixture stress -Profile hitch_gameplay -Device R9TR30LB53J -KeepInstalled `
  -FrameGuard off -MeasureSeconds 60 -HitchThreshold 45 -HitchViews both

# A7 M1 bez sond (kontrola artefaktu)
tools/experiment-3d-android.ps1 -Fixture stress -Profile hitch_gameplay -Device R9TR30LB53J -KeepInstalled `
  -FrameGuard off -MeasureSeconds 60 -HitchThreshold 45 -HitchViews both -HitchNoProbes

# souhrn
tools/hitch-summary.ps1 -Path <hitch-near.json>,<hitch-cab.json> -Out <summary.json>
```

## 2. M0 – PC dry run (RTX 4060, 1280×720)

| Běh | snímky | P50 | P95 | P99 | max | průměr | `main_update` |
|---|---:|---:|---:|---:|---:|---:|---:|
| s recorderem + 15 sondami | 4 398 | 12,99 | 19,53 | 21,81 | 31,29 | 13,64 | 10,83 |
| bez sond | 5 617 | 10,74 | 12,18 | 12,96 | 21,81 | 10,68 | 8,40 |
| **rozdíl (režie)** | −1 219 | +2,25 | **+7,35** | +8,85 | +9,48 | **+2,96** | **+2,43** |

Režie recorderu samotného: **44,1 µs/snímek** (0,044 ms). Zbytek je cena sond v produkčních cestách: `traffic.advance` se volá za každé auto a podkrok (147 974 volání za 60 s), `view.sync` má osm podsond. **M0 tedy neprochází původním cílem posunu < 1 ms**; výsledky M1 jsou atribuce, ne čisté měření plynulosti.

Vozidla se skutečně rozjela: `car_distance_world` ≈ 100 252, `train_distance_world` ≈ 18 442 (s recorderem); bez sond 99 459 / 18 442. Fixture `stress`: 32 aut, 5 vlaků. Pomalé snímky nad 25 ms byly téměř výhradně `traffic.process > traffic.advance` (11 ze 14; 8 primárních, 3 následné), jeden H4 a dva H5. Všechny následné měly 2 podkroky dopravy místo 1.

## 3. M1 – Galaxy Tab A7 (SM-T500)

Podmínky: Android 12 (SDK 31), USB, `cz.vlacky.hra.benchmark`, `-KeepInstalled`, `-FrameGuard off`, 60 s na pohled, teplota baterie **24,0 °C před / 25,0 °C po**, nabíjeno (100 %), kryt otevřený a displej awake. `near`: 3D viewport 1280×768, stíny vypnuté. `cab`: 1600×960, stíny zapnuté. Pohledy se proto nesrovnávají absolutně.

| Pohled | snímky | P50 | P95 | P99 | max | průměr | `main_update` | auto / vlak |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `near` | 1 530 | 38,57 | 51,66 | 55,92 | 105,37 | 39,23 | 32,45 | 99 257 / 18 442 |
| `cab` | 1 505 | 39,03 | 50,96 | 57,32 | 91,49 | 39,89 | 33,16 | 100 147 / 18 442 |

Režie recorderu na A7: **118,4 / 122,0 µs/snímek**. Režie sond na A7 se neměřila; PC M0 dává +2,43 ms `main_update` a +7,35 ms P95. **P95 v tabulce je proto horní odhad zatížený atribucí, ne čistá plynulost.**

### 3.1 P95 po 5s oknech – rozhodující je začátek

| Okno (s) | `near` P95 | `cab` P95 |
|---|---:|---:|
| 0–5 | **64,1** | **67,0** |
| 5–10 | 50,0 | 56,5 |
| 10–15 | 37,9 | 38,7 |
| 15–20 | 52,1 (outlier 105 ms) | 45,5 |
| 20–60 | 38,2–47,8 | 39,7–47,4 |

Prvních ~10 s je zřetelný cold-start transient (průměr 52,5 / 50,7 ms proti ~36–42 ms dál). Po 10. sekundě zůstává 31 pomalých snímků v `near` a 44 v `cab`, tj. ~2,4 % / ~3,4 % zbývajících snímků. Celookenní P95 51–52 ms (sondový běh) tedy netvoří trvalý stav, ale zejména první sekundy a jeden 105ms outlier v 16,34 s.

### 3.2 Třídy H1–H5, celé 60s okno

Tabulky 3.2–3.6 popisují běh **se sondami**; jeho P95 a délky řetězů jsou zatížené režií. Čistý běh bez sond je v 3.7.

| Třída | near primární | near následné | near celkem | cab primární | cab následné | cab celkem |
|---|---:|---:|---:|---:|---:|---:|
| H1 | 4 | 87 | 91 | 15 | 83 | 98 |
| H1n | 1 | 0 | 1 | 4 | 1 | 5 |
| H2 | 0 | 0 | 0 | 0 | 0 | 0 |
| H3 | 0 | 0 | 0 | 0 | 0 | 0 |
| H4 | 7 | 0 | 7 | 3 | 3 | 6 |
| H5 | 9 | 12 | 21 | 25 | 7 | 32 |
| **celkem** | **21** | **99** | **120** | **47** | **94** | **141** |

Podíl pomalých snímků: `near` 7,8 %, `cab` 9,4 %. **Většina pomalých snímků jsou následné** (near 99/120 = 82,5 %, cab 94/141 = 66,7 %). Z nich má 98/99 (`near`) a 92/94 (`cab`) 2 podkroky dopravy místo mediánu 1. H1 u následných je téměř výhradně `traffic.process > traffic.advance` (86/87 near, 81/83 cab).

### 3.3 Stejný běh po 10 s (bez cold-startu)

| Třída | near primární | near následné | cab primární | cab následné |
|---|---:|---:|---:|---:|
| H1 | 2 | 11 | 12 | 4 |
| H1n | 1 | 0 | 1 | 0 |
| H4 | 1 | 0 | 0 | 0 |
| H5 | 9 | 7 | 25 | 2 |
| **celkem** | **13** | **18** | **38** | **6** |

Po 10 s je `near` stále částečně řetězený (18 následných, 17 s catch-up), ale `cab` už téměř ne: 38 primárních proti 6 následným. Cab primární H1 jsou hlavně `controller.camera` (9 snímků, 4,1–4,6 ms), `controller.model_lod` (2 snímky, 3,8–4,4 ms) a 1× `traffic.advance`; jde o snímky 45–48 ms, tj. jen mírně nad prahem. Near i cab H5 (9 / 25 primárních) jsou ploché posuny bez jedné dominující sondy.

### 3.4 Nejdelší řady – dobíhání dopravy jako zesilovač

| Pohled | řad | max. řada | začátek–konec | průměr frame | traffic | advance | podkroky |
|---|---:|---:|---|---:|---:|---:|---:|
| near | 21 | **79** | 1,02–5,25 s | 54,7 | 22,2 | 19,2 | 1,99 |
| cab | 47 | **83** | 2,10–6,64 s | 55,4 | 24,0 | 21,0 | 1,99 |

Medián `traffic.advance` je 10,5 / 10,7 ms. Jakmile frame přesáhne ~50 ms, `step()` na A7 rozdělí dopravu na 2 podkroky; `traffic.advance` se zhruba zdvojnásobí a další frame zůstává nad 50 ms. Strop `MAX_FRAME_CATCH_UP` (66,7 ms) sice drží maximum na 2 podkrocích, ale **nezastaví self-sustaining smyčku**, dokud se frame nedostane pod ~50 ms. Dlouhé řady začínají v prvních sekundách po startu, kdy je frame dlouhý z render/čekání.

### 3.5 Tři nejhorší snímky

| Pohled | t | frame | update | render | before | rest | třída | klíčové sondy |
|---|---:|---:|---:|---:|---:|---:|---|---|
| near | 16,34 s | 105,4 | 57,2 | 5,0 | 43,1 | 4,4 | H4 | traffic.advance +23,9; draw_wait 62,1 |
| near | 1,02 s | 95,7 | 43,5 | 49,7 | 2,5 | 18,9 | H4 | view.sync +1,2; render 49,7 |
| near | 2,99 s | 69,6 | 57,4 | 9,8 | 2,5 | 16,7 | H5 | traffic.advance +6,8; substeps 2 |
| cab | 3,21 s | 91,5 | 46,9 | 42,6 | 2,0 | 7,3 | H4 | traffic.advance +9,0; draw_wait 89,4 |
| cab | 3,06 s | 89,3 | 44,9 | 42,4 | 2,0 | 5,1 | H4 | traffic.process +9,8; render 42,4 |
| cab | 3,62 s | 80,9 | 48,2 | 30,7 | 1,9 | 7,3 | H4 | traffic.advance +11,3; render 30,7 |

Nejhorší snímky jsou **render/čekání (H4)**, ne jedna drahá sonda. `before_step_ms` 43,1 a `draw_wait_ms` 62,1 u 105ms snímku, `render_phase_ms` 42,6 a `draw_wait_ms` 89,4 u cab 91ms snímku. Část z nich je v úvodním transientu; 105ms snímek v 16,34 s je už mimo něj a je samostatný outlier.

### 3.6 Periodicita a struktury

- **H2 nepotvrzeno.** Nejsilnější bin rozestupů primárních pomalých snímků má 10 % (`near`) a 9 % (`cab`), hluboko pod prahem 50 %. Cab má slabý shluk 0,255–0,295 s (dohromady ~24 %), což je jen **náznak** periody ~0,26 s (ModelLOD), ne potvrzení.
- **H3 nepotvrzeno.** Žádné skoky `builds`, `OBJECT_COUNT` ani `OBJECT_NODE_COUNT`; alokace/GC se v datech neprojevily.
- **H1n** je vzácný (1 / 5 snímků), takže nesledovaný kód (`_refresh_wishes`, 2D `_draw` apod.) není hlavní příčinou.

### 3.7 Kontrola bez sond (`-HitchNoProbes`)

Stejný `stress`, stejné pohledy, `-FrameGuard off`, 60 s; tentokrát recorder bez `CpuProbe`. Podkroky dopravy jsou odvozené ze **skutečné `traffic_delta_ms`** (`get_process_delta_time`) vzorcem `RoadTraffic.run_frame/step` (strop `MAX_FRAME_CATCH_UP`, `SLOW_FRAME_STEP` pro delta > 1,5×`FINE_STEP`). Teplota 25,0 → 26,0 °C; běh byl pozdější a teplejší, přesto rychlejší.

**Čisté hodnoty:**

| Metrika | near celé | near 10–60 s | cab celé | cab 10–60 s |
|---|---:|---:|---:|---:|
| P50 | 36,98 | 36,82 | 37,22 | 37,05 |
| P95 | **42,89** | **41,09** | **42,88** | **42,25** |
| P99 | 56,82 | 43,47 | 49,19 | 44,36 |
| max | 85,21 | 50,15 | 100,86 | 54,10 |
| průměr | 37,24 | 36,48 | 37,45 | 37,08 |
| pomalé ≥45 ms | 56 (3,5 %) | 5 (0,4 %) | 32 (2,0 %) | 7 (0,5 %) |
| snímky >50 ms | 44 (2,7 %) | 1 | 13 (0,8 %) | 1 |

**Srovnání s běhy se sondami:**

| Metrika | near sondy | near bez | cab sondy | cab bez |
|---|---:|---:|---:|---:|
| P95 celé okno | 51,66 | **42,89** | 50,96 | **42,88** |
| pomalé ≥45 ms | 120 (7,8 %) | 56 (3,5 %) | 141 (9,4 %) | 32 (2,0 %) |
| snímky >50 ms | 88 (5,8 %) | 44 (2,7 %) | 85 (5,7 %) | 13 (0,8 %) |
| řetězy ≥45 ms: počet / max | 21 / 79 | 14 / 37 | 47 / 83 | 23 / 5 |
| řetězy >50 ms: počet / max | 10 / 57 | 9 / 33 | 8 / 45 | 7 / 4 |
| následné / primární | 99 / 21 | 42 / 14 | 94 / 47 | 9 / 23 |

**Ověření vzorce:** na 261 pomalých snímcích M1 (120 `near`, 141 `cab`) se **skutečnou `traffic_delta_ms`** a skutečným čítačem sedí 100 %. To ověřuje jen variantu se skutečnou deltou, kterou nyní bezsondový režim používá; dřívější agregátní test s délkou předchozího snímku (5 019 / 5 010) už není směrodatný. V bezsondovém běhu skutečný čítač není.

**Závěr k hypotéze: částečně artefakt, ne čistý artefakt.**

- Mechanismus 2 podkroků je reálný i bez sond: `near` má 44 snímků >50 ms a jeden řetěz 37 snímků; `cab` 13 snímků >50 ms a řetěz max. 5 (≥45 ms), resp. 4 (>50 ms).
- Režie sond ale zhruba **zdvojnásobí** počet pomalých i >50ms snímků (`near` 3,5→7,8 %, `cab` 2,0→9,4 %) a v `cab` vytáhne řetěz z max. 5 na 83 snímků (≥45 ms), u >50 ms ze 4 na 45. Čisté P95 42,9 ms proti 51,0–51,7 ms se sondami znamená, že **většina dřívějšího P95 rozdílu a dlouhý cab řetěz byly artefakt režie sond**.
- Teplota a pořadí běhu rozdíl nevysvětlují: bezsondový běh byl pozdější a o 1 °C teplejší, přesto rychlejší.

### 3.8 Volitelné ustálené okno v běžném benchmarku

`-SteadyFromSeconds N` (výchozí 0 = vypnuto) přidá do výsledku případu `steady = {from_s, frames, p50, p95, p99, mean, main_update}` ze snímků s časem ≥ N s. Délka se kontroluje pro **skutečné `seconds` případu** (config případu, jinak `-MeasureSeconds`); musí být > N + 10 s, jinak harness skončí jasnou chybou. Prakticky to funguje s profily, které mají dlouhé okno, nebo s `-MeasureSeconds > N + 10`. Při vypnutí je výstup i `method_revision` (`shared-view-controller-v6`) beze změny; `steady` se do logu posílá samostatným řádkem `BENCH_3D_STEADY`, aby se nevynutil limit 1024 B na Androidu.

```powershell
tools/experiment-3d.ps1 -Fixture stress -Benchmark -Gameplay -PeopleViews near -MeasureSeconds 25 -SteadyFromSeconds 10
```

Ověřeno krátkým PC během (`stress`, `near`, 25 s): plné okno P50/P95/P99 18,53 / 34,92 / 42,60 ms; `steady` od 10 s (755 snímků) 18,92 / 29,66 / 36,48 ms, `main_update` 15,84 ms. Guard běžel produkčně, takže se v okně měnilo rozlišení; jde jen o ověření harnesse, ne o výkonnostní závěr.

## 4. Závěr

1. **Vysoká jistota – režie sond většinu P95 rozdílu nafukuje.** Čisté P95 je 42,89 ms (`near`) a 42,88 ms (`cab`) proti 51,66 / 50,96 ms se sondami. Pomalé snímky ≥45 ms klesly z 7,8 / 9,4 % na 3,5 / 2,0 %, snímky >50 ms z 88 / 85 na 44 / 13. Většina dřívějšího „P95 51–52 ms“ a dlouhého cab řetězu byla artefakt režie sond.
2. **Vysoká jistota – mechanismus 2 podkroků je reálný, ale zesílený.** I bez sond má `near` 44 snímků >50 ms a jeden řetěz 37 snímků; `cab` 13 snímků >50 ms a řetěz max. 5 (≥45 ms), resp. 4 (>50 ms). Režie sond ale počet pomalých snímků zhruba zdvojnásobí a v `cab` vytáhne řetěz z max. 5 na 83 snímků (≥45 ms), u >50 ms ze 4 na 45.
3. **Vysoká jistota – žádná periodická operace ani skok struktur.** H2 i H3 jsou nulové v obou režimech; výjimkou není ani slabý cab shluk ~0,26 s (pod 50 %).
4. **Střední jistota – cold start je reálný i bez sond.** Prvních 5 s P95 61,5 / 55,0 ms, 5–10 s 59,0 / 42,8 ms; po 10 s P95 41,1 / 42,3 ms a pomalé jen 0,4 / 0,5 %. Celookenní čisté P95 42,9 ms je lepší číslo plynulosti než 51–52 ms, ale pořád obsahuje úvodní transient.
5. **Střední až nízká jistota – rozdělení primárních příčin.** Bez sond je většina primárních snímků H5 (11/14 `near`, 20/23 `cab`), H4 render/čekání jen 3+3; H1/H1n nelze bez sond určit. Cab camera/ModelLOD (10 + 2 H1) pochází jen z probe běhu a bezsondový běh ho nepotvrzuje ani nevyvrací.

**Nízká jistota:** přesný podíl GPU/v-sync na H4 (recorder měří `before_step`/`render_phase`/`draw_wait`, ne GPU time); přesné rozdělení „artefakt vs reálný řetěz“ je omezené jednou čistou runou a teplotou 25→26 °C; chování s produkčním guardem.

## 5. Doporučené navazující běhy (nespouštěny)

| Běh | Co by rozhodl |
|---|---|
| **M2** A7, stejné pohledy, produkční guard, recorder | zda guard reaguje na první transient a zda řetěz dopravy vzniká i s guardem; atribuce, ne plynulost |
| **M1 opakovat 2×** | teplotní/order drift, stabilita úvodního transientu a podílu H5 |
| **M3** A7, `map` 2D `stress`, 60 s | zda je plochý posun H5 i ve 2D (simulace) nebo jen v 3D (renderer) |
| **A7 bez sond opakovat 2×** (jednou už hotovo) | potvrdit čisté P95 42,9 ms a rozdělení artefakt vs reálný řetěz; teplotní/order drift |
| **Delší warmup / výřez 10–60 s** v harnessi | metodická oprava: dnešní 2s warmup na A7 nezachytí cold-start; není to produkční změna |
| **Samostatná etapa dopravy** (jen se schválením) | zda změna `SLOW_FRAME_STEP`/hystereze podkroků odstraní self-sustaining řetěz; mimo E5 i mimo Maintenance VI |

## 6. Meze a rizika

- Naměřené hodnoty se sondami jsou zatížené režií (PC M0: +2,43 ms `main_update`, +7,35 ms P95); na A7 se režie neměřila přímo, ale bezsondový běh ukázal její velikost nepřímo. **P95 ze sondového M1 není plynulost; čisté P95 42,9 ms je lepší odhad, ale také z jednoho běhu.**
- Jeden běh na pohled v každém režimu; žádné ABBA, žádné opakování. Sondy: 24→25 °C; bez sond: 25→26 °C a pozdější běh. Přesto byl bezsondový běh rychlejší, takže teplota rozdíl nevysvětluje; přesné rozdělení artefakt vs reálný řetěz ale zůstává nejisté.
- `near` a `cab` mají jiný viewport a stíny; absolutní srovnání mezi nimi není korektní.
- Klasifikace je heuristika podle prahu; H1 vs H4 u snímků s velkou oběma složkami rozhoduje přebytek, ne absolutní hodnota. V bezsondovém režimu H1/H1n neexistují.
- `traffic_delta_ms` je delta, kterou doprava skutečně dostala (`get_process_delta_time`), v sondovém i bezsondovém běhu; v bezsondovém běhu se z ní jen odvozují podkroky, protože čítač není aktivní. Vzorec sedí 100 % na 261 pomalých snímcích M1 se skutečnou deltou; nejde o přímý čítač.
- Moto G73 se neměřil; žádná změna `scripts/`, verze ani tagu.
- Android cesta ověřena 2026-12-10: `tablet`/`regular` doběhl se 7 případy v JSONu a `hitch_gameplay`/`near` 25 s měl v Android `results.json` připojené `steady` (402 snímků, P50/P95/P99 37,51 / 40,86 / 42,57 ms).
- Menší známé věci: recorder čte interní `Probe._counters`; `TOP_PROBES` a lokální `column` jsou nevyužité; `-FromSeconds` vztahuje procenta k celému oknu, ne k výřezu; Android `-MeasureSeconds` je zatím jen pro `hitch_gameplay`.
