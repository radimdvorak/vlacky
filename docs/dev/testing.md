# Testování

Podrobnosti k testům. Pravidla pro výběr profilu, kdy spouštět `Full` a kdy neopakovat běh jsou v [AGENTS.md](../../AGENTS.md#ověřování).

## Spouštění

`tests/run.ps1` spouští sady jako headless Godot (`--script res://tests/<sada>_test.gd`), paralelně přes `-Jobs` (výchozí 3, rozsah 1–4). Logy a `results.json` jdou do `%TEMP%\vlacky-tests-<guid>\`.

| Parametr | Význam |
|---|---|
| `-Profile <název>` | Profil; výchozí `Quick`. `-List` vypíše profily a jejich sady |
| `-Suite <sada>[,…]` | Vlastní výběr sad místo profilu |
| `-Godot <cesta>` | Engine (jinak `GODOT_CONSOLE` nebo PATH) |
| `-TimeoutSeconds <s>` | Přepíše limity všech sad; `0` = výchozí limity sad |

Před během runner v pevném pořadí:
1. zkontroluje chybějící `.uid` u `.gd` a `.import` u assetů (zastaví běh dřív, než by import mohl zamaskovat necommitnutá metadata),
2. zkontroluje UTF-8 bez BOM u `.gd`, `.md` a `.json` (`.ps1` jsou vyjmuty kvůli PowerShellu 5.1 a české diakritice),
3. ověří úplnost importní cache `.godot/imported/` proti `dest_files` ve všech `.import` souborech a při neúplné cache jednou spustí `--headless --path . --import --quit` (timeout 90 s). Import přijme jen po potvrzeném dokončení fází, bez chyb, s úplnou a stabilní cache. Pokud Godot po dokončení importu neukončí, runner zastaví pouze svůj procesový strom a dokončený import přijme; nejednoznačný výsledek selže bez opakování.

`tests/test-godot-import.ps1` deterministicky ověřuje rozhodovací logiku a stromové ukončení: čerstvý import, dokončený import s visícím potomkem, neúplnou cache, chyby v logu, zahřátou cache a chybějící `.uid` / `.import` metadata.

## Profily

| Profil | Sady |
|---|---|
| `Quick` | `world_store`, `advanced_play` (jen smoke scénáře), `continuous_erasing`, `building`, `world_input` |
| `Full` | LPT pořadí: `play_traffic`, `play_roads`, `play_world`, `view_models`, `building`, `world_store`, `advanced_play`, `world_input`, `view_core`, `astronomy`, `view_ui`, `view_cache`, `zoom`, `erasing`, `track_connections`, `continuous_erasing`, `loading`, `station_placement` |
| `Navigation` | `world_input`, `zoom` |
| `Railway` | `erasing`, `track_connections`, `continuous_erasing` |
| `Cargo` | `loading`, `station_placement` |
| `Saving` | `world_store` |
| `UI` | `view_models`, `building`, `world_input`, `view_core`, `astronomy`, `view_ui`, `view_cache` |
| `Astronomy` | `astronomy` (čisté astronomické moduly, nebeské hodiny, Planetárium a dalekohled) |
| `Performance` | `perf_timing` (časové limity závislé na hardwaru a sestavě; mimo `Full`, `UI` a `Astronomy`) |
| `Play` | `play_traffic`, `play_roads`, `play_world`, `advanced_play` (všechny integrační scénáře rozdělené do 4 sad nad `tests/play_suite_base.gd`) |
| `Simulation` | `building_simulation` (průzkum, mimo `Full`) |
| `Story` | `story_simulation` (průzkum, mimo `Full`) |

Původní monolit `tests/view_test.gd` je rozdělený do tematických sad nad společnou bází `tests/view_suite_base.gd` (společné pomocníky, manifest a časování): `view_core` (základní 3D, synchronizace, přejezdy a scénové pohledy), `view_ui` (UI, dotyk, kamery, kabina a vstupní stres), `astronomy` (astronomie, nebeské hodiny, Planetárium, dalekohled a stromové kontroly oblohy), `view_models` (postavičky, animace a LOD) a `view_cache` (cache, culling a výkonové invarianty bez časových limitů). Časové kontroly s hardwarově/sestavově závislými limity jsou oddělené v `tests/perf_timing_test.gd` (profil `Performance`). `tests/view_test.gd` zůstává jen ruční vizuální/diagnostický vstup (`--b1-visual=`, `--cull-only`, `--*-only`), mimo profily.

Výchozí časový limit je 30 s. Pravidlo je **limit ≈ 3× měřený čas při `-Jobs 1`** na referenčním/pomalém stroji (zaokrouhleno na praktický násobek; po větším růstu sady přeměř a uprav `$suiteTimeouts`). Vyšší limity: `play_traffic` 300 s (měřeno 218–227 s v `Full`/`Play @3–4`, ponecháno), `play_roads` 300 s (~150 s), `advanced_play` 90 s (~67 s), `play_world` 300 s (90 → 300, baseline již 102–105 s > 90 s), `advanced_play:smoke` 30 s, `world_store` 210 s (60 → 210, baseline 69–71 s > 60 s), `view_core` 180 s (`-Jobs 1` 54,7 s), `view_ui` 150 s (41,3 s), `astronomy` 150 s (49,3 s), `view_models` 300 s (94,5 s; `character_lod_checks` sám ~77 s), `view_cache` 90 s (26,9 s), `perf_timing` 60 s (19,8 s), `building` 90 s (měřeno 81–84 s v `Full`, pod 90 s ponecháno), `world_input` 180 s (60 → 180, baseline 59–64 s > 60 s při @4), `building_simulation` a `story_simulation` 180 s.

Změny timeoutů fáze 3: `play_world` 90 → 300, `world_store` 60 → 210, `world_input` 60 → 180 (všechny tři už na baseline `53a7f57d` na tomto PC překračovaly starý limit, nejde o regresi dělení), `view_ui` 180 → 150, `astronomy` 240 → 150, `view_cache` 180 → 90, `perf_timing` 120 → 60 (sjednocení na ≈3× měřený `-Jobs 1`), `view_models` 240 → 300 (94,5 s × 3 ≈ 284 s); zrušen starý limit `view`. Při selhání runner vypíše souhrn zachycených chyb s `at:` umístěním (do 40 unikátních), posledních 25 řádků a cestu k logu.

### LPT pořadí a doporučení `-Jobs`

Profilové seznamy jsou statické LPT (Longest Processing Time first) pořadí sestupné podle naměřených časů na tomto PC (fáze 3, 2026-12-15, revize `fa6132ba` / baseline `53a7f57d`): nové sady podle `-Jobs 1`, ostatní podle průměru `Full @3/@4` a `UI @3`. Pořadí je údržbová hodnota, ne skryté chování runneru – po větší změně sad/časů je přeměř. `Quick` zůstává v původním pořadí, protože `advanced_play` v něm běží jako krátký smoke a jeho délka se samostatně neměřila.

- `-Jobs 3` doporuč pro běžnou souběžnou práci agentů (na tomto PC `Full` 396–398 s, `UI` 146,7 s; využití workerů 97,5 %, resp. 96,9 %).
- `-Jobs 4` doporu pro samostatný plný běh na klidném stroji: `Full` 301,2 s (o ~24 % rychleji než @3; baseline @4 298,0 s vs @3 373,2 s). Při @4 měřeno jen 1×, při @3 2× (druhé běhy 396,1 s a 372,1 s; výsledky se shodují).

Měření provádí `tools/measure-test-profiles.ps1` (PowerShell s BOM): parametry `-Worktree`, `-Revision`, `-Profile`, `-Jobs`, `-Repeat`, `-TimeoutSeconds`, `-Suite` (vlastní pořadí bez zásahu do kódu), `-Out`. Běhy jsou sekvenční, výstupní JSON neobsahuje osobní cesty a nese `Commit`, `Dirty`, `GodotVersion`, `WallSeconds`, `SumWorkSeconds`, `Utilization`, `CriticalPathSeconds`, `OffsetsSource` a per-suite `StartOffsetSeconds`/`EndOffsetSeconds`. Pro starší revizi bez offsetů v `results.json` se offsety rekonstruují z pořadí a časů (FCFS) a označí `reconstructed-fcfs`. Před měřením nesmí běžet jiná zátěž; každou konfiguraci měř alespoň 1×, `Full` pokud možno 2×. Naměřené hodnoty fáze 3 (sekvence, opakování): baseline `Full @3` 373,2 a 372,1 s (2×), `Full @4` 298,0 s, `UI @3` 203,2 s, `Play @3` 217,4 s, `view @1` 199,8 s; nová revize staré pořadí `Full @3` 406,6 s, `Full @4` 330,8 s, `UI @3` 182,0 s, `Play @3` 218,7 s; nová LPT `Full @3` 397,6 a 396,1 s (2×), `Full @4` 301,2 s, `UI @3` 146,7 s, `Astronomy @3` 49,1 s, `Play @3` 219,7 s; nové sady `-Jobs 1`: `view_core` 54,8 s, `view_ui` 41,3 s, `astronomy` 49,3 s, `view_models` 94,6 s, `view_cache` 26,9 s, `perf_timing` 19,9 s. `view_models` jednou při měření selhal na časovacím detailu `_walk_integration_checks` (1 z 4521 kontrol); v `Full @3/@4` a `UI` prošla.

`play_traffic` zůstává nerozdělený: v `Full @3` je celkový součet práce ~1 160 s, dolní mez kritické cesty `1 160/3 ≈ 387 s > 222 s` (`play_traffic`), takže rozdělení kritickou cestu `Full @3` nezkrátí; ve `Full @4` je dolní mez `~291 s > 222 s`, rovněž bez přínosu (a dělení přidá ~15 s režie za další sadu). V samotném profilu `Play @3` je sice zeď 219,7 s rovna `play_traffic` (219,6 s) a rozdělení by teoreticky mohlo zkrátit jen tento profil, ale `Full` je hlavní cíl a přínos pro něj není; proto se nerozděluje.

### Podmínky profilu `Performance`

`perf_timing` obsahuje jen kontroly s pevným časovým limitem v mikrosekundách/milisekundách (pár Slunce+Měsíc, události jednoho dne, pět planet, měsíce Jupiteru + pět disků, triangulace husté multi-smyčky chodníku a indexace dlouhých chodníků). Jsou to hardwarová měření, ne funkční invarianty, proto nejsou ve `Full`, `UI` ani `Astronomy`. Aby měření mělo smysl, spouštěj profil na klidném stroji bez souběžné zátěže s `-Jobs 1`; v debug/headless GDScriptu jsou limity volnější než cílové hodnoty v release (viz texty kontrol) a na pomalém PC mohou první dvě kontroly v debugu selhat i při zdravém kódu. Pro ověření cílových limitů je potřeba release běh (`--headless --script` s exportním/release executable); `tests/run.ps1` používá vývojový konzolový engine, takže debug výsledky ber jako orientační a release podmínky ověř podle dostupného exportního template. Windows exportní template `4.7.2.stable` je sice k dispozici, ale je zkompilovaný bez podpory path overrides (`--path` odmítá s hláškou o `disable_path_overrides=no`), takže pro měření v release je potřeba exportovaný PCK/standalone build nebo vlastní release binary s podporou path overrides.

## Pomocníci (`tests/test_support.gd`)

- `TestSupport.settle_animations(tree)`: dokončí krátké animace.
- `TestSupport.advance_animations(tree, seconds)`: částečný posun animace.
- `TestSupport.fresh_world(tree, previous, object_history := false, multiple_stations := false)`: izolovaný svět pro testy bez ukládání.
- Ovládání pro testy: `select_station`, `select_tool`, `tap_button`, `button_center`, `group_of_action`.
- Skutečné časovače vstupu, ukládání a nutné uvolnění audia musí zůstat ověřené; `settle_animations` je nenahrazuje.
- Testy ukládání používají vlastní dočasný adresář. Běžné sady mají `persistence_enabled = false`.
- Stav vstupu na vyžádání vrací `Main.input_state_snapshot()` (aktivní ukazatel, dotyky, panování, čekající obnovení po pauze, otevřené modály a ve 3D i stav `ViewMode`); bez vyžádání nic neběží. Regrese zamrzání menu ve 3D kryjí `view_ui` (`_modal_input_lock_checks`, `_hud_touch_checks`, `_pointer_stick_checks` a deterministický stres `_input_stress_checks` se seedem 314159 přes reálné `root.push_input()`) a `world_input` (`_input_self_heal_checks`).
- Noční audit `tests/simulation/audit.gd::_leftover_issues()` hlásí i zaseknutý vstup (`stuck_input`) ze snapshotu; kontrola jen čte stav, takže nemění RNG simulace ani formát replaye (1/2).

## Simulace (průzkum)

- `tools/simulate_building.ps1`: stavění. Parametry `-Seeds` (výchozí 731, 2026, 42), `-Steps` (60), `-Replay <soubor>`, `-Render`, `-SelfTest`, `-ProfileRoads`, `-TimeoutSeconds` (120).
- `tools/simulate_play.ps1`: hra. Parametry `-Profile Town | RoadsStress | Generated | Village`, `-Seeds` (101, 2026, 731), `-Steps` (30), `-Replay`, `-SelfTest`.
- Replay hry nese `format` (chování harnessu při nahrávání). Nové záznamy mají `format: 2`: čekání při `view_switch`, `save_reload` a startu seedu běží se zmrazeným časem a drženou simulací. Záznam bez `format` se přehraje jako `format: 1` s původním čekáním; neznámý formát se odmítne. Změnu chování harnessu, která mění replay, označ novým formátem.
- Hlídač hry (`tests/simulation/play_watch.gd`) nehlásí `road_deadlock` ani `car_stalled` u čekání, které způsobilo auto zastavené dítětem, a to i přes řetěz front, otoček a železničních přejezdů (`_held_set`). Rozhoduje podle testů z `road_traffic.gd`: čekání omluví jen tehdy, když by se auto rozjelo po dočasném zvednutí zastavených a jimi držených aut ze silnice. Posuzuje jen auta, která čekají déle než sekundu, a čítače `Stats` po svých dotazech vrací zpět. Cyklus bez zastaveného auta i jiná nezávislá překážka zůstávají nálezem `road_deadlock`; počítání `car_stalled` se navíc pozastaví u každého auta do 220 px od zastaveného auta. Známá mez: auto na křižovatce, kterému držená auta blokují plánovaný směr, může po chvíli najít jiný volný výjezd přes `_free_exit`; do té doby se jeho čekání omlouvá. Naopak auto na stop čáře, za kterou do 8 px začíná přejezd zavřený jen drženými auty na jeho druhé straně, nedostane křižovatku a jeho čekání se hlásí. Scénáře jsou v `play_traffic` (`_stopped_car_*`, `_real_deadlock_near_stop`).
- Výstupy a replay soubory zůstávají v temp. Nenulový výsledek je nález: běh neoznačuj jako úspěšný. Po opravě přidej zkrácenou reprodukci do odpovídající regresní sady.

## 3D LOD a vzhled

- Render určený k posouzení vzhledu musí mít `view.model_lod_enabled = true`. Hra to zapíná v `view_mode.gd` mimo měřicí profily; bez toho se auta a vagony kreslí záložními kvádry.
- Ruční srovnání 2D renderu po 3D kole (hřiště, přejezd, loďka, čekající vlak): `tests/view_test.gd -- --cull-only --cull-renders=<adresář>` bez `--headless`.
- Kontaktní tabule REF/A/B po návratu 3D→2D (hřiště, loďka, přejezd zavřený i otevřený, čekající vlak) a 3D A/B hřiště a loďky, s čítači kresby ve 3D fázi: `tools/b1-contact-sheet.ps1` bez `--headless`, výstup v `%TEMP%\vlacky-b1-visual\`.
- Kontroly s LOD modely: `view_models` (`character_lod_checks.gd`), `view_ui` (`lamp_checks.gd`, `painted_view_checks.gd`, `snowman_checks.gd`), `view_core` (`christmas_view_checks.gd`, `smoke_variants_checks.gd`; scénové pohledy). Vzhled vozidel má mít i variantu s LOD modely.
- Pomocné `*_checks.gd` volají jednotlivé sady, např. `building_test.gd` volá `lamp_checks` a `snowman_checks`; rodina `play_*` (`advanced_play`, `play_world`, `play_roads`, `play_traffic`) volá `garden_checks`, `boat_checks`, `playground_checks`, `house_door_checks` a `road_geometry_checks`.

## Výsledky a porovnání

- `results.json` v `%TEMP%\vlacky-tests-<guid>\` obsahuje `Profile`, `Jobs`, `Seconds`, `Checks`, `FailedSuites` a pole `Suites` s výsledky sad. Nově nese také provenienci: `Commit` (plný SHA `HEAD`), `Dirty` (bool podle `git status --porcelain`), `DiffHash` (krátký SHA-256 necommitnutého stavu, jen když je špinavý strom), `StartedAt` (ISO 8601 UTC začátek běhu sad, stejný nulový bod jako offsety a `Seconds`), `GodotVersion` (řádek `--version`), `TimeoutSeconds` (přepis, `0` = výchozí limity). Bez dostupného gitu jsou hodnoty `null` a běh neselže. Každá sada má `Timeout` (skutečný limit po přepisu), `StartOffsetSeconds`/`EndOffsetSeconds` vůči začátku běhu, `Worker` a pořadí spuštění `Order`.
- Porovnávej jen stejné profily, stejný počet kontrol a stejný počet workerů. Rychlejší `Quick` nenahrazuje `Full`.
- Naměřená čísla zapisuj do `work/`, neodhaduj je.

## Manifest kontrol, fixtury a časy skupin

- Zapnutí je jen opt-in: `VLACKY_CHECK_MANIFEST=<adresář>` (nebo `<soubor>.json`). Každá sada pak při `_check` zapíše svůj manifest (`<sada>.json`) ze společného `tests/check_manifest.gd`; bez proměnné se chování, počty ani výsledky kontrol nemění.
- Sloučení a porovnání: `tools/test-manifest.ps1 -Merge <adresář> -Out <manifest.json>` a `tools/test-manifest.ps1 -Before <před.json> -After <po.json> [-Remap "view=astronomy"] [-AllowMoves] [-AllowFixtureChanges] [-AllowProfileChanges]`. Porovnává multiset normalizovaných labelů po sadách i globálně, počty, výsledky, profily z `$profiles` v `tests/run.ps1`, podpisy fixtur a hlásí kontroly, které změnily sadu; exit 1 při nepovoleném rozdílu. Normalizace nahrazuje jen měřená čísla a dynamické hodnoty labelů (časové údaje typu `median … us`, `wall … ms`, `… s real`, dále `@Button@NNNN`, LOD tuple, počty cache, `id N -> M`, `N of 100`); pravidla jsou v `tests/check_manifest.gd` a stejná pravidla aplikuje `tools/test-manifest.ps1` při čtení obou manifestů (i starších). Ověření po dělení: `.\tools\test-manifest.ps1 -Before work\testing-productivity\check-manifest-53a7f57d.json -After work\testing-productivity\check-manifest-534af74f.json -AllowMoves -AllowFixtureChanges -AllowProfileChanges` → exit 0, globálně 0 chybějících/nových/změněných kontrol (přesuny sad, profily a strukturální `suite-start` fixtury jsou výslovně povolené).
- Podpis fixtury (`CheckManifest.fixture_signature`) je SHA-256 statické části `WorldStore.capture` (trasy, stavby bez animovaných houpaček/kolotočů a růstu záhonů, krajina, silnice, chodníky, toky, přejezdy) + denní fáze, sezóna, počasí, Vánoce, vzhled, nástroj, pauza, nastavení 3D/grafiky (stíny, FPS čtení, sledovací kamera, šetřič baterie, mřížka, magnet), kamera, režim pohledu a počty entit. Měnící se hodnoty (pozice vlaků/aut, `day_progress`, odpočet sezóny, fáze animací) vynechává, aby byl podpis mezi běhy stejný. Sady zapisují `suite-start`, sady rozdělené z `view` navíc `group-start`/`group-end` pro každou logickou skupinu v `_run()`.
- Základní manifest a tabulka časů `view` jsou v `work/testing-productivity/` (popis viz tamní `README.md`); nový manifest po dělení a diff proti základnímu jsou tamtéž (`check-manifest-<SHA>.json`, `split-diff-<SHA>.md`).
- Časy skupin původní sady `view` (nyní skupiny v `view_*`/`astronomy`/`perf_timing`): `VLACKY_VIEW_TIMING=1` nebo user arg `--timing` (např. `.\tests\run.ps1 -Suite view_ui -Jobs 1` s prostředím); bez zapnutí se nic neměří ani nevypisuje. Řádky `VIEW_TIMING view<TAB>skupina<TAB>ms<TAB>kontrol` jdou do stdout/logu sady.
