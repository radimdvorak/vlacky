# Maintenance VIII-D fáze 2–3 – diff manifestu po dělení `view`

Porovnání základního manifestu `check-manifest-53a7f57d.json` (revize `53a7f57dfd9036bfcb75e0642bf0895b182b94ec`) s novým manifestem `check-manifest-534af74f.json` (revize `534af74f8c84a8a9d41b3f8c8b70b2f6d5f2547f`, čistý strom, `Full` + `Performance`; manifest byl po fázi 3 přegenerovaný z uložených raw labelů podle rozšířené normalizace).

## Přesný příkaz a výsledek

```powershell
.\tools\test-manifest.ps1 -Before work\testing-productivity\check-manifest-53a7f57d.json -After work\testing-productivity\check-manifest-534af74f.json -AllowMoves -AllowFixtureChanges -AllowProfileChanges
```

Výsledek: **exit 0**, `Výsledek: BEZ ROZDÍLŮ (přesuny sad povoleny)`. `-Remap` se nepoužívá, protože jedna sada `view` se dělí na pět nových sad (nelze ji přemapovat na jeden cíl); `-AllowMoves` povoluje přesuny kontrol mezi sadami, `-AllowFixtureChanges` strukturální `suite-start` fixtury a `-AllowProfileChanges` úmyslné změny profilů.

## Čísla

- Počty kontrol: před **16 641** (16 639 pass, 2 fail), po **16 641** (16 639 pass, 2 fail), rozdíl **0**.
- Globální multiset bez sad: **0 chybějících, 0 nových, 0 změněných**.
- Sady: chybí jen původní `view`, nových 6 položek = 5 nových sad + `perf_timing`; změněných kontrol **0**; nástroj vypisuje 10 106 kontrol změnilo sadu (včetně 6 časových kontrol přesunutých do `perf_timing`).
- Profily: 14 očekávaných rozdílů – `Full` a `UI` mají místo `view` všech pět nových sad, nově `Astronomy` (`astronomy`) a `Performance` (`perf_timing`).
- Fixtury: 150 před, 155 po, **7 rozdílů** – jen strukturální `suite-start` (6 nových sad včetně `perf_timing`, chybí `suite-start|view`). Všech **136** `group-start`/`group-end` fixtur základního `view` má po dělení **shodný podpis** (0 rozdílů).

## Normalizace dynamických labelů (fáze 3)

Do `tests/check_manifest.gd` (`NORMALIZATION_RULES`) a stejně do `tools/test-manifest.ps1` bylo doplněno 5 pravidel:

| Původní dynamická část labelu | Normalizovaný tvar |
|---|---|
| `(@Button@NNNN)` | `(@Button@<num>)` |
| `([5, 6, 5] -> [0, 0, 16])` | `(<lods> -> <lods>)` |
| `box-style cache stays within its limit (161)` | `box-style cache stays within its limit (<num>)` |
| `(id 131 -> 132)` | `(id <num> -> <num>)` |
| `never the same piece twice in a row (70 of 100)` | `never the same piece twice in a row (<num> of 100)` |

Manifest byl přegenerován z uložených labelů bez opakování testů. Počty unikátních labelů: před normalizací (staré manifesty) 15 589 unikátních uložených labelů, po normalizaci 15 577; normalizace sloučí jen dvě očekávané rodiny opakování stejné kontroly: 9× `No STOP HUD button ... (@Button@<num>)` a 5× `No STOP popover button ... (@Button@<num>)` (dohromady 14 původních kontrol, četnost 9+5 zůstává); žádnou jinou odlišnou kontrolu nesloučí (ověřeno porovnáním raw labelů před/po: jediné dva kolizní tvary jsou tyto dvě rodiny).

## Výslovně vysvětlené rozdíly před normalizací (18 dvojic stejných kontrol)

1. 14× `No STOP ... button can eat a chord release (@Button@NNNN)` – dynamické ID Godot uzlu (`@Button@3074…3107` → `@Button@711…744`), všech 14 kontrol prošlo.
2. `Zooming reshapes the LOD levels ... ([5, 6, 5] -> ...)` vs. `([6, 5, 5] -> ...)` – dynamické pořadí úrovní LOD, stejná kontrola `painted_view_checks.run`.
3. `The 2D box-style cache stays within its limit (161)` vs. `(124)` – dynamický čítač naplněné cache v `character_lod_checks.run`.
4. `150 s real leap ... (id 131 -> 132)` vs. `(id 129 -> 130)` – běhový čítač `_day_jump_id` v `_time_sky_fix_checks`.
5. `advanced_play: Advent ... (70 of 100)` vs. `(71 of 100)` – stávající náhodný label nezměněné sady `advanced_play`, oba běhy prošly.

Všechny tyto hodnoty jsou nyní normalizované, takže po přegenerování manifestu vycházejí jako shodné kontroly.

## Naměřené časy nových sad (`-Jobs 1`, fáze 3, revize `c752acfb`)

| Sada | Kontroly | Čas | Poznámka |
|---|---:|---:|---|
| `view_core` | 714 | 54,8 s | |
| `view_ui` | 861 | 41,3 s | |
| `astronomy` | 4 369 | 49,3 s | |
| `view_models` | 4 521 | 94,6 s | `character_lod_checks.run` ~77 s; 1× selhala kontrola `_walk_integration_checks`, v `Full`/`UI` prošla |
| `view_cache` | 177 | 26,9 s | |
| `perf_timing` | 6 | 19,9 s | 1–2 očekávané časové faily debug běhu |

## Měření profilů (fáze 3, sekvenčně, `-TimeoutSeconds 600`, opakování)

| Konfigurace | Zeď (s) | Součet práce (s) | Využití | Kritická cesta (s) | Opakování |
|---|---:|---:|---:|---:|---:|
| baseline `53a7f57d` Full @3 | 372,7 (373,2; 372,1) | 1 078,8 | 96,5 % | 372,1 | 2× |
| baseline `53a7f57d` Full @4 | 298,0 | 1 100,2 | 92,3 % | 297,6 | 1× |
| baseline `53a7f57d` UI @3 | 203,2 | 345,1 | 56,6 % | 203,0 | 1× |
| baseline `53a7f57d` Play @3 | 217,4 | 532,6 | 81,7 % | 217,4 | 1× |
| baseline `53a7f57d` view @1 | 199,8 | 199,6 | 99,9 % | 199,6 | 1× |
| nová revize staré pořadí Full @3 | 406,6 | 1 158,9 | 95,0 % | 406,6 | 1× |
| nová revize staré pořadí Full @4 | 330,8 | 1 175,2 | 88,8 % | 330,8 | 1× |
| nová revize staré pořadí UI @3 | 182,0 | 422,2 | 77,3 % | 182,0 | 1× |
| nová revize staré pořadí Play @3 | 218,7 | 538,3 | 82,0 % | 218,7 | 1× |
| nová revize staré pořadí Astronomy @3 | 49,7 | 49,5 | 33,3 % | 49,6 | 1× |
| nová revize LPT Full @3 | 396,8 (397,6; 396,1) | 1 160,7 | 97,5 % | 396,8 | 2× |
| nová revize LPT Full @4 | 301,2 | 1 163,8 | 96,6 % | 301,2 | 1× |
| nová revize LPT UI @3 | 146,7 | 426,2 | 96,9 % | 146,7 | 1× |
| nová revize LPT Play @3 | 219,7 | 541,5 | 82,2 % | 219,7 | 1× |
| nová revize LPT Astronomy @3 | 49,1 | 48,9 | 33,2 % | 49,0 | 1× |

Poznámka: baseline offsety jsou rekonstruované FCFS z časů a pořadí (starší runner je nezapisoval), nové běhy mají offsety přímo z `results.json`. Procenta: LPT proti starému pořadí nové revize `Full @3` −2,4 %, `Full @4` −8,9 %, `UI @3` −19,4 %; proti baseline `Full @4` +1,1 %, `Full @3` +6,5 %, `UI @3` −27,8 %, `Play @3` +1,0 %. Hypotéza Full −15–25 % se nenaplnila (dělení přidalo ~7–8 % práce na startech nových sad); cílený `UI` −30–50 % také těsně nenaplněn (−27,8 %), `Play` beze změny (kritickou cestu drží `play_traffic`). `play_traffic` se nedělí: ve `Full @3/@4` je kritická cesta dána součtem práce (`~1 160/3 ≈ 387 s` a `~1 164/4 ≈ 291 s` > 222 s), rozdělení by `Full` nezkrátilo.

## Profily, timeouty a `Performance`

- LPT pořadí v `tests/run.ps1`: `Full`: `play_traffic`, `play_roads`, `play_world`, `view_models`, `building`, `world_store`, `advanced_play`, `world_input`, `view_core`, `astronomy`, `view_ui`, `view_cache`, `zoom`, `erasing`, `track_connections`, `continuous_erasing`, `loading`, `station_placement`; `UI`: `view_models`, `building`, `world_input`, `view_core`, `astronomy`, `view_ui`, `view_cache`; `Play`: `play_traffic`, `play_roads`, `play_world`, `advanced_play`. Pořadí je statická údržbová hodnota měřená 2026-12-15.
- Timeouty: `play_world` 90 → 300, `world_store` 60 → 210, `world_input` 60 → 180 (všechny tři už nad starým limitem na baseline 53a7f57d); `view_ui` 180 → 150, `astronomy` 240 → 150, `view_cache` 180 → 90, `perf_timing` 120 → 60, `view_models` 240 → 300; zrušen limit `view`. Pravidlo ≈ 3× měřený `-Jobs 1`.
- Release/export template `4.7.2.stable` je k dispozici, ale `--headless --path . --script` odmítá `--path` (chybí `disable_path_overrides=no`), takže release limity nebyly levně ověřeny; podmínka je exportovaný PCK/standalone build nebo release binary s path overrides. Debug `perf_timing` má očekávané 1–2 časové faily (limity nezměněny).
