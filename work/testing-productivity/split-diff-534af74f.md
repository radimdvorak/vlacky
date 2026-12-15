# Maintenance VIII-D fáze 2–3 a opravy review – diff manifestu po dělení `view`

Porovnání základního manifestu `check-manifest-53a7f57d.json` (revize `53a7f57dfd9036bfcb75e0642bf0895b182b94ec`) s novým manifestem `check-manifest-534af74f.json` (sdílený název z revize po dělení `534af74f8c84a8a9d41b3f8c8b70b2f6d5f2547f`; obsah po normalizaci fáze 3 a po opravách review: `view_cache` a `perf_timing` přeměřeny na pracovním stromu nad `68ae94f4`, zbylých 17 sad převzato z uložených manifestů `534af74f`, protože se jejich testovací kód v review nezměnil; sloučený manifest nese `commit` = `68ae94f4ac99177d076a8b7f67c4f96004cf8625`). Manifest je `Full` + `Performance`, 19 sad, 16 643 kontrol (16 641 pass, 2 fail), 155 fixtur.

## Přesný příkaz a výsledek

```powershell
.\tools\test-manifest.ps1 -Before work\testing-productivity\check-manifest-53a7f57d.json -After work\testing-productivity\check-manifest-534af74f.json -AllowMoves -AllowFixtureChanges -AllowProfileChanges -AllowNewChecks
```

Výsledek: **exit 0**, `Výsledek: BEZ ROZDÍLŮ (přesuny sad a nové kontroly povoleny)`. `-Remap` se nepoužívá, protože jedna sada `view` se dělí na pět nových sad (nelze ji přemapovat na jeden cíl); `-AllowMoves` povoluje přesuny kontrol mezi sadami, `-AllowFixtureChanges` strukturální `suite-start` fixtury, `-AllowProfileChanges` úmyslné změny profilů a `-AllowNewChecks` jen výslovně vypsané nové kontroly/sady (chybějící/změněné kontroly a změny fixtur, skupin nebo režimu zůstávají chybou).

## Čísla

- Počty kontrol: před **16 641** (16 639 pass, 2 fail), po **16 643** (16 641 pass, 2 fail), rozdíl **+2** (dvě nové funkční kontroly; `view_cache` 179, `perf_timing` 6, `Full` 16 637).
- Globální multiset bez sad: **0 chybějících, 2 nové, 0 změněných**; nové jsou jen výslovně vypsané rozdělené kontroly:
  - `A dense multi-loop footpath splits all holes into triangulable pieces` (`view_cache`),
  - `Long footpaths in 3D and railside indexes keep their cell budget` (`view_cache`).
- Sady: chybí jen původní `view`, nových 6 položek = 5 nových sad + `perf_timing`; změněných kontrol **0**; nástroj vypisuje 10 106 kontrol změnilo sadu (včetně 6 časových kontrol přesunutých do `perf_timing`).
- Profily: 14 očekávaných rozdílů – `Full` a `UI` mají místo `view` všech pět nových sad, nově `Astronomy` (`astronomy`) a `Performance` (`perf_timing`).
- Fixtury: 150 před, 155 po, **7 rozdílů** – jen strukturální `suite-start` (6 nových sad včetně `perf_timing`, chybí `suite-start|view`). Všech **136** `group-start`/`group-end` fixtur základního `view` má po dělení **shodný podpis** (0 rozdílů); nové funkční kontroly jsou inline v `_run` a skupinovou fixturu nepřidávají.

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

Všechny tyto hodnoty jsou nyní normalizované, takže po přegenerování manifestu vycházejí jako shodné kontroly. Po opravách review a přidání dvou funkčních kontrol je unikátních normalizovaných labelů 15 579 (15 577 + 2) a počet uložených `rawLabels` zůstává 347.

## Rozdělení funkčních a časových podmínek (`perf_timing` → `view_cache`)

| Původní kontrola (původní soubor) | Funkční část nyní | Časová část nyní |
|---|---|---|
| `sun+moon state pair stays fast (median … us, target < 50 us in release)` (`sun_moon_checks.gd`) | žádná kombinovaná podmínka; funkční chování Slunce/Měsíce zůstává v `astronomy` (`sun_moon_checks.run`) | `perf_timing`, stejný label, limit 250 µs |
| `One civil day of sun+moon events stays under 120 ms (got … ms)` (`sun_moon_checks.gd`) | žádná kombinovaná podmínka; funkční události v `astronomy` (`sun_moon_checks.run`) | `perf_timing`, stejný label, limit 120 ms |
| `Five naked-eye planets compute in under 1 ms (median … us, target < 500)` (`planet_checks.gd`) | žádná kombinovaná podmínka; funkční planetární kontroly v `astronomy` (`planet_checks.run`) | `perf_timing`, stejný label, limit 1000 µs (proti 500 µs v release) |
| `Moons plus five discs compute in under 5 ms (median … us)` (`planet_checks.gd`, konec `_telescope_checks`) | žádná kombinovaná podmínka; funkční dalekohledové kontroly v `astronomy` (`planet_checks.run`) | `perf_timing`, stejný label, limit 5000 µs |
| `A dense multi-loop footpath splits all holes quickly (… ms) into triangulable pieces` (`view_test.gd`) | `view_cache`: `A dense multi-loop footpath splits all holes into triangulable pieces` – triangulovatelnost všech dílů + otevřené otvory všech 4 smyček, bez časového limitu | `perf_timing`, stejný label, jen `multi_ms < 1000` (volání `_walkway_polygons` ponecháno) |
| `Long footpaths in 3D and railside indexes stop at their cell budget` (`view_test.gd`) | `view_cache`: `Long footpaths in 3D and railside indexes keep their cell budget` – `_index_cells <= MAX_INDEX_CELLS` pro `Scenery` i `RailsideBlockers`, bez časového limitu | `perf_timing`, stejný label, jen `long_ms < 2000` (volání `_index` ponechána) |

Prošlo se všech 6 kontrol předávaných do `perf_timing` i ostatní časové labely ve `Full`/`UI`/`Astronomy`: žádná další kombinovaná funkčně-časová podmínka se nepřesouvala; labely s `wall`/`real`/`got` v `astronomy_checks` měří syntetický čas nebo throttling chování, ne hardwarový časový limit. Časové limity v `perf_timing` zůstaly původní, takže ve `Full` nechybí žádná funkční podmínka.

## Opravy review (shrnutí)

- `tools/test-manifest.ps1`: mapy labelů jsou ordinal (case-sensitive); změny skupiny uvnitř sady a změny `mode` jsou chybou a vždy se vypíšou; `-AllowFixtureChanges` povolí jen `suite-start`, změny `group-start`/`group-end` se vypisují celé a jsou chybou vždy; přidán `-AllowNewChecks` (povolí jen nové kontroly/sady, chybějící/změněné zůstávají chybou); opraven výpis změněných polí fixtur.
- `tests/check_manifest.gd` a sady: `record_suite_fixture` kontroluje `enabled()` před `WorldStore.capture` a hashováním a `suite-start` počítá nejvýše jednou; cesta `.json` je jen pro jednu sadu (runner exit 2 při více sadách, `finish()` odmítne přepsat cizí manifest).
- `tests/run.ps1` a `tests/godot-import.ps1`: timeout sady je jednou příznakem `TimedOut`; výsledek `Stop-GodotProcessTree` se kontroluje, po timeoutu se ukončení opakuje nejvýše 3× a při selhání je sada FAIL (timeout) i po pozdějším platném souhrnu; import helper má stejný bounded retry; fallback zabíjí jen procesy s ověřeným časem vzniku (shoda s `Process.StartTime` ≤ 50 ms), neznámý/neshodný čas jen varuje a nezabíjí. Git se volá s `-C $projectRoot`; `DiffHash` hashuje i obsah nesledovaných souborů (změna obsahu změní otisk).
- Manifest: `view_cache` přeměřen na 179 kontrol (2 nové funkční bez limitu); `perf_timing` přeměřen 2× (`-Jobs 1`): 6 kontrol, 1 fail (`sun+moon` 323,7/332,3 µs; planety 995/963 µs pass). Do výsledkové části manifestu byla kvůli známému kolísání debug časování převzata shoda s původním manifestem `534af74f` (2 faily: `sun+moon` a planety); labely, fixtury i `rawLabels` odpovídají původnímu měření. Ostatních 17 sad je z uložených manifestů `534af74f` (kód jejich testů se v review nezměnil).

## Flaky `view_models` (otevřené riziko)

Kontrola `A wish-bubble figure keeps its mesh at index 0 and its bubble across the settle swap and LOD changes` (`tests/character_lod_checks.gd:5449`, `_walk_integration_checks`) selhala 1× z 4 521 kontrol při měření fáze 3. V review proběhly 3 běhy `view_models` na nové revizi a 1 běh baseline `view`:

| Běh | Konfigurace | Výsledek | Čas | Poznámka |
|---|---|---|---:|---|
| nová revize 1 | `-Suite view_models -Jobs 1 -TimeoutSeconds 600` | 4 521 kontrol, PASS | 94,66 s | |
| nová revize 2 | `-Suite view_models -Jobs 1 -TimeoutSeconds 600` | 4 521 kontrol, **FAIL** | 95,50 s | `Index p_index = 1 is out of bounds` na řádcích 5441/5447, kontrola 5449 (wish-bubble) |
| nová revize 3 | `-Suite view_models -Jobs 1 -TimeoutSeconds 600` | 4 521 kontrol, PASS | 96,23 s | |
| baseline `53a7f57d` 1 | `-Suite view -Jobs 1 -TimeoutSeconds 600` | 10 648 kontrol, sada FAIL | 203,29 s | wish-bubble kontrola prošla; selhala jen časová kontrola `sun+moon state pair stays fast` (333,6 µs) |

JSONy jsou v `phase3-measurements/review-flaky-new-view_models-r1.json` až `r3.json` a `review-flaky-baseline-view-r1.json`; běhy nové revize mají `Commit=68ae94f4…`, `Dirty=true` (pracovní strom review měl necommitnuté opravy, které nemění kód `view_models`), baseline běh je z worktree `53a7f57d`. Limit ~10 min (3× nová + 1× baseline ≈ 9,4 min) neumožnil druhý baseline běh, takže flake na baseline není potvrzený ani vyloučený (1 běh) a zůstává otevřeným rizikem.

## Naměřené časy nových sad (`-Jobs 1`, fáze 3, revize `c752acfb`)

| Sada | Kontroly | Čas | Poznámka |
|---|---:|---:|---|
| `view_core` | 714 | 54,8 s | |
| `view_ui` | 861 | 41,3 s | |
| `astronomy` | 4 369 | 49,3 s | |
| `view_models` | 4 521 | 94,6 s | `character_lod_checks.run` ~77 s; flaky wish-bubble kontrola viz sekce výše |
| `view_cache` | 177 (po review 179) | 26,9 s | +2 funkční kontroly přesunuté z `perf_timing` |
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

Poznámka: baseline offsety jsou rekonstruované FCFS z časů a pořadí (starší runner je nezapisoval), nové běhy mají offsety přímo z `results.json`. Procenta: LPT proti starému pořadí nové revize `Full @3` −2,4 %, `Full @4` −8,9 %, `UI @3` −19,4 %; proti baseline `Full @4` +1,1 %, `Full @3` +6,5 %, `UI @3` −27,8 %, `Play @3` +1,0 %. Hypotéza Full −15–25 % se nenaplnila (dělení přidalo ~7–8 % práce na startech nových sad); cílený `UI` −30–50 % také těsně nenaplněn (−27,8 %), `Play` beze změny (zeď 219,7 s se rovná délce `play_traffic` 219,6 s). `play_traffic` se nedělí: ve `Full @3` je využití workerů 97,5 % a součet práce ~1 160,7 s (na 3 workery ~386,9 s, tedy zeď ~397 s určuje součet práce a jeho rozložení, ne délka jedné sady); `play_traffic` sám ~219,6 s, po rozdělení by workery zůstaly vytížené ostatní prací a přibylo by ~15 s režie. Ve `Full @4` je využití 96,6 %, součet ~1 163,8 s (~291 s na worker) a zeď 301,2 s, rovněž bez přínosu; jen v `Play @3` je zeď 219,7 s rovna `play_traffic` (219,6 s), ale `Full` je hlavní cíl. Sloupec kritické cesty je doplňková metrika z offsetů, ne důkaz o `play_traffic`; tím je součet práce a využití workerů.

## Profily, timeouty a `Performance`

- LPT pořadí v `tests/run.ps1`: `Full`: `play_traffic`, `play_roads`, `play_world`, `view_models`, `building`, `world_store`, `advanced_play`, `world_input`, `view_core`, `astronomy`, `view_ui`, `view_cache`, `zoom`, `erasing`, `track_connections`, `continuous_erasing`, `loading`, `station_placement`; `UI`: `view_models`, `building`, `world_input`, `view_core`, `astronomy`, `view_ui`, `view_cache`; `Play`: `play_traffic`, `play_roads`, `play_world`, `advanced_play`. Pořadí je statická údržbová hodnota měřená 2026-12-15.
- Timeouty: `play_world` 90 → 300, `world_store` 60 → 210, `world_input` 60 → 180 (všechny tři už nad starým limitem na baseline 53a7f57d); `view_ui` 180 → 150, `astronomy` 240 → 150, `view_cache` 180 → 90, `perf_timing` 120 → 60, `view_models` 240 → 300; zrušen limit `view`. Pravidlo ≈ 3× měřený `-Jobs 1`.
- Runner po opravách review: timeout příznak `TimedOut`, kontrolovaný `Stop-GodotProcessTree` s max 3 pokusy, FAIL (timeout) i při pozdějším platném souhrnu, ověření času vzniku (≤ 50 ms) s varováním a žádným zabitím při neznámém čase; `DiffHash` hashuje obsah untracked souborů, git s `-C $ProjectRoot`.
- Release/export template `4.7.2.stable` je k dispozici, ale `--headless --path . --script` odmítá `--path` (chybí `disable_path_overrides=no`), takže release limity nebyly levně ověřeny; podmínka je exportovaný PCK/standalone build nebo release binary s path overrides. Debug `perf_timing` má očekávané 1–2 časové faily (limity nezměněny).
