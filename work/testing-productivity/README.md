# Maintenance VIII-D – fáze 1: manifest kontrol, fixtury a časy skupin `view`

Tato složka obsahuje podklady fáze 1 úkolu Testing Productivity (VIII-D): reprodukovatelný manifest všech kontrol profilu Full (14 sad), podpis výchozího stavu sdílených fixtur a naměřenou tabulku časů skupin `view` jako základ pro dělení sady.

## Soubory

- `check-manifest-53a7f57d.json` – základní manifest kontrol všech 14 sad profilu Full z výchozí revize `53a7f57dfd9036bfcb75e0642bf0895b182b94ec` (po C0, včetně regresních kontrol Planetária). Manifest je anonymizovaný: neobsahuje cesty, uživatelská jména, časové značky ani názvy stroje.
- `view-group-timing-53a7f57d.md` – tabulka časů, počtů kontrol a závislosti na fixtuře / sdíleném `_world` pro každou logickou skupinu `view` (jedno měření `-Jobs 1`, `VLACKY_VIEW_TIMING=1`).
- `check-manifest-534af74f.json` – manifest všech sad (`Full` + `Performance`) po dělení a po normalizaci fáze 3.
- `split-diff-534af74f.md` – anonymizovaný diff proti základnímu manifestu včetně přesného příkazu (exit 0), normalizačních pravidel a tabulky měření.
- `phase3-measurements/` – anonymizované JSON výstupy `tools/measure-test-profiles.ps1` z fáze 3 (baseline 53a7f57d a nová revize, staré i LPT pořadí, opakování).
- `README.md` – tento popis formátu a ověření.

## Zapnutí a ověření manifestu

Manifest je opt-in jen prostředím; bez něj sady mění jen jednu no-op větev kolem `_check` a chování, počty ani výsledky kontrol se nemění.

```powershell
$env:VLACKY_CHECK_MANIFEST = Join-Path $env:TEMP 'vlacky-manifest-full-1'
Remove-Item -Recurse -Force $env:VLACKY_CHECK_MANIFEST -ErrorAction SilentlyContinue
.\tests\run.ps1 -Profile Full -Jobs 1
.\tools\test-manifest.ps1 -Merge $env:VLACKY_CHECK_MANIFEST -Out work/testing-productivity/check-manifest-53a7f57d.json
.\tools\test-manifest.ps1 -Before work/testing-productivity/check-manifest-53a7f57d.json -After work/testing-productivity/check-manifest-53a7f57d.json
```

`tests/run.ps1` při každém spuštění předá sadám:

- `VLACKY_CHECK_PROFILES` – mapování profil → sady vytvořené z `$profiles` v `tests/run.ps1` (ne ruční seznam; zahrnuje i profily Simulation a Story),
- `VLACKY_CHECK_SUITE` a `VLACKY_CHECK_MODE` (`full`, nebo `smoke` pro `advanced_play` v profilu Quick),
- `VLACKY_CHECK_COMMIT` – aktuální `HEAD` (při dostupném gitu).

Sady samotné zapisují přes společný `tests/check_manifest.gd`: každá sada volá `_manifest = CheckManifest.new()` a v `_check` metodu `record(ok, label)`, na konci `finish()`. Moduly `tests/*_checks.gd` volají předanou callable `_check` (nebo `t._check` na `SceneTree`), takže jejich kontroly jdou přes stejné místo sady. Dočasné soubory sad zapisují do adresáře z `VLACKY_CHECK_MANIFEST` jako `<sada>.json`; sloučení dělá `tools/test-manifest.ps1 -Merge`.

### Formát manifestu

Jednosoubor sady (`vlacky-check-manifest-suite/1`) i sloučený manifest (`vlacky-check-manifest/1`) jsou kompaktní JSON bez odsazení a bez gzipu. Klíče jsou serializované setříděné (Godot `JSON.stringify`), pořadí kontrol odpovídá pořadí volání v sadě.

Sloučený manifest:

```json
{
  "format": "vlacky-check-manifest/1",
  "version": 1,
  "commit": "<plný SHA HEAD při generování>",
  "profiles": { "Full": ["play_traffic", "..."], "UI": ["view_models", "building", "world_input", "view_core", "astronomy", "view_ui", "view_cache"], "...": [] },
  "totals": { "checks": 0, "passed": 0, "failed": 0 },
  "suites": {
    "view_ui": {
      "mode": "full",
      "count": 0, "passed": 0, "failed": 0,
      "groups": ["_run", "_graphics_settings_checks", "..."],
      "labels": ["<normalizovaný label>", "..."],
      "rawLabels": ["<surový label jen když se liší od normalizovaného>", "..."],
      "checks": [[groupIndex, labelIndex, result, rawIndex], "..."],
      "fixtures": [ { "stage": "suite-start|group-start|group-end", "group": "view_ui|<skupina>", "world": "<sha256>", "...": "..." } ]
    }
  }
}
```

- `result` je `0` = pass, `1` = fail.
- `rawIndex` je `-1`, když se surový label rovná normalizovanému (běžná většina); jinak odkazuje do `rawLabels`. Tím jsou surové labely ponechané jen u kontrol s měřeným číslem.
- `groups` zachycuje jméno aktuální funkce/fáze pro `view` (volání `_xxx_checks()`, `preload(...).run(...)` a `await preload(...).run_in_tree(...)`); inline kód mezi voláními v `_run()` má skupinu `_run`. Pro ostatní sady je skupinou název sady.
- `count`/`passed`/`failed` jsou kontrolní součty; `tools/test-manifest.ps1` ověřuje, že `count` sedí s délkou `checks`.
- `profiles` je přesná mapa z `$profiles` v `tests/run.ps1` (řazení klíčů abecedně); `mode` sady odlišuje plný běh od `advanced_play` smoke v Quick. Příslušnost kontroly k profilu je daná sadou; pro `advanced_play` platí, že Quick spouští jen smoke podmnožinu plné sady (manifest z Full nese `mode: "full"` a plný výčet kontrol; samostatný manifest z Quick by měl `mode: "smoke"`).

### Normalizace identifikátoru

Identita kontroly je dvojice **(sada, normalizovaný label)** s četností (multiset); výsledek pass/fail je atribut kontroly. Normalizují se jen čísla měření, která se mezi běhy mění; běžná čísla (souřadnice, počty, verze, mezní hodnoty typu `< 500`) zůstávají součástí labelu, aby se různé kontroly neslily. Pravidla v `tests/check_manifest.gd`:

| Vzor v labelu | Zástupný tvar |
|---|---|
| `median ±N.N us` | `median <num> us` |
| `got ±N.N ms` | `got <num> ms` |
| `wall N ms` | `wall <num> ms` |
| `limit N, wall` | `limit <num>, wall` |
| `in ±N.N s real` | `in <num> s real` |
| `bound N, about` | `bound <num>, about` |
| `evaluates N ephemeris samples` | `evaluates <num> ephemeris samples` |
| `x100 clock runs N body updates` | `x100 clock runs <num> body updates` |
| `in 60 steps (got N)` | `in 60 steps (got <num>)` |
| `rebuilds N times in 40 steps` | `rebuilds <num> times in 40 steps` |
| `no new ephemeris (got N)` / `evaluates no ephemeris (got N)` | obdoba s `<num>` |
| `inside the real window (got N)` / `stays throttled (got N)` / `next pair (got N)` | obdoba s `<num>` |
| `quickly (N ms)` | `quickly (<num> ms)` |
| `finishes (N ms)` | `finishes (<num> ms)` |
| `@Node2D@N:<Node2D#M>` | `@Node2D:<Node2D>` |
| `in place (N creates, M updates)` | `in place (<num> creates, <num> updates)` |
| `(snapshot { … })` | `(snapshot <state>)` |
| `advances with the travelled distance (A -> B)` | obdoba s `<num> -> <num>` |
| `DTO bob (peak A m)` / `full strength (residual B m)` | obdoba s `<num>` |
| `(max slots seen N)` | `(max slots seen <num>)` |
| `JD forward (count N, step S s)` | obdoba s `<num>` |
| `no synchronous sun_events (sync count N, warm-up M)` | obdoba s `<num>` |
| `(@Button@N)` | `(@Button@<num>)` |
| `([a, b, c] -> [d, e, f])` | `(<lods> -> <lods>)` |
| `box-style cache stays within its limit (N)` | `box-style cache stays within its limit (<num>)` |
| `(id N -> M)` | `(id <num> -> <num>)` |
| `never the same piece twice in a row (N of 100)` | `never the same piece twice in a row (<num> of 100)` |

Pokrývá to známé časovací a dynamické labely (`sun_moon_checks` median/event, `astronomy_checks` wall/real clock a počty rebuildů/samples v reálném čase, `planet_checks` median, `view_test` triangulace a snapshoty vstupu, `play_world_test` první rebuild, `character_lod_checks` fázi/rezidua/max slots, `_day_events_prefetch_checks` počty cache, ID uzlů v `_finished_feature_veil_checks`, počty aktualizací textury, dynamická ID tlačítek `@Button@N` a zbylé numerické hodnoty labelů přidané ve fázi 3). Stejná pravidla aplikuje `tools/test-manifest.ps1` při čtení obou manifestů, takže i starší uložený manifest jde porovnat bez opakování testů. Surový label zůstává v `rawLabels` pro dohledatelnost (u snapshotů je delší, ale je jen u těchto kontrol). Dva běhy se porovnávají podle normalizovaných labelů; surová čísla se mezi běhy lišit smějí. Normalizace fáze 3 sloučí jen dvě očekávané rodiny opakování stejné kontroly (9× HUD a 5× popover `@Button@<num>`); počty unikátních labelů 15 589 → 15 577, žádná jiná odlišná kontrola se nesloučí.

### Podpis fixtury

Podpis (`CheckManifest.fixture_signature(world)`) je deterministický kompaktní slovník:

- `world` – SHA-256 kanonického JSONu statické části `WorldStore.capture(world)`: `version`, `tracks`, `stations`, `switches`, `landscape`, `streams`, `lakes`, `pools`, `generated_ground`, `roads`, `forest_roads`, `road_signs`, `walkways`, `loose_wagons`, `features` (bez pole `swing`/`carousel` u hřišť a `growth` u zahrad, protože se mění animací/simulací).
- `day_phase`, `season`, `season_auto`, `weather`, `christmas`, `appearance`, `tool`, `paused`.
- nastavení pohledu/grafiky: `shadows`, `performance_info`, `chase_camera`, `battery_saver`, `grid`, `magnet`, `camera` (`[x, y, zoom]` zaokrouhleno na 0,001), `view` (`mode`, `preparing`, `in_3d`, nebo `null`).
- počty entit: `counts` (`tracks`, `trains`, `cars`, `cargo`, `boats`, `features`, `stations`, `switches`, `loose_wagons`) a `trains`/`cars` (index koleje/počet vagonů, druhy aut).
- Vědomě vynechané živé hodnoty: pozice a směr vlaků/aut/bohatství, `day_progress`, `season_auto_remaining`, fáze houpačky/kolotoče a růst záhonů, časovače a procesní ID – jinak by se podpis měnil každým snímkem a nebyl reprodukovatelný.
- Pro `null` svět (první skupina `bridge_height_view_checks.run_quick` běží před vytvořením `_world`) vrací `{"world": "none"}`.

`fixtures` obsahují `suite-start` na začátku každé sady (u sad s `TestSupport.fresh_world` po vytvoření prvního světa; u `world_store` po prvním `_fresh_world` v izolovaném temp adresáři; u sad stavějících `main.tscn` přímo po inicializaci prvního světa) a u `view` navíc `group-start` a `group-end` před/po každém volání skupiny v `_run()`. Podle `group-start` se po dělení ověří, že přesunutá skupina startuje ve stejném stavu; podle `group-end` a dalšího `group-start` je vidět, které skupiny sdílejí mutovaný `_world` a jsou závislé na pořadí.

## Fáze 2 – rozdělení sad

Fáze 2 rozdělila `view` na `view_core`, `view_ui`, `astronomy`, `view_models`, `view_cache` nad `tests/view_suite_base.gd` a časové kontroly přesunula do `perf_timing` (profil `Performance`). Nový manifest všech sad (`Full` + `Performance`) je `check-manifest-534af74f.json`; anonymizované porovnání se základním manifestem včetně vysvětlení dynamických labelů je v `split-diff-534af74f.md`.

## Fáze 3 – normalizace, LPT, měření, timeouty

- Normalizace: doplněno 5 pravidel (viz tabulka výše), manifest přegenerován z uložených labelů bez opakování testů. Přesný příkaz porovnání a výsledek (exit 0, globálně 0 chybějících/nových/změněných) jsou v `split-diff-534af74f.md`.
- LPT pořadí v `tests/run.ps1` (statická údržbová hodnota, měřeno 2026-12-15 na tomto PC): `Full` = `play_traffic`, `play_roads`, `play_world`, `view_models`, `building`, `world_store`, `advanced_play`, `world_input`, `view_core`, `astronomy`, `view_ui`, `view_cache`, `zoom`, `erasing`, `track_connections`, `continuous_erasing`, `loading`, `station_placement`; `UI` = `view_models`, `building`, `world_input`, `view_core`, `astronomy`, `view_ui`, `view_cache`; `Play` = `play_traffic`, `play_roads`, `play_world`, `advanced_play`. `Quick` zůstává původní (smoke `advanced_play` má jinou délku).
- Měření (`tools/measure-test-profiles.ps1`, sekvenčně, `-TimeoutSeconds 600`, bez zátěže): baseline `53a7f57d` `Full @3` 372,7 s (2×), `Full @4` 298,0 s, `UI @3` 203,2 s, `Play @3` 217,4 s, `view @1` 199,8 s; nová revize staré pořadí `Full @3` 406,6 s, `Full @4` 330,8 s, `UI @3` 182,0 s, `Play @3` 218,7 s; nová LPT `Full @3` 396,8 s (2×), `Full @4` 301,2 s, `UI @3` 146,7 s, `Astronomy @3` 49,1 s, `Play @3` 219,7 s; nové sady `-Jobs 1` 54,8/41,3/49,3/94,6/26,9/19,9 s. Plná tabulka včetně součtu práce, využití a kritické cesty je v `split-diff-534af74f.md`; JSONy jsou v `phase3-measurements/`.
- Závěr: LPT zrychlilo novou revizi proti starému pořadí o 2,4 % (`Full @3`), 8,9 % (`Full @4`) a 19,4 % (`UI @3`). Proti baseline je `Full @4` +1,1 %, `Full @3` +6,5 %, `UI @3` −27,8 %, `Play @3` +1,0 %; hypotéza `Full` −15–25 % se nenaplnila (dělení přidalo ~7–8 % práce na startech nových sad). `play_traffic` se nedělí: ve `Full @3/@4` je kritická cesta daná součtem práce, ne délkou `play_traffic`.
- Timeouty: `play_world` 90→300, `world_store` 60→210, `world_input` 60→180 (všechny tři už na baseline 53a7f57d nad starým limitem), `view_models` 240→300 (≈3× 94,6 s), `view_ui` 180→150, `astronomy` 240→150, `view_cache` 180→90, `perf_timing` 120→60; zrušen limit `view`; pravidlo ≈ 3× měřený `-Jobs 1`.

## Porovnání manifestů (`tools/test-manifest.ps1`)

```powershell
# přesná shoda (reprodukovatelnost / před po ve stejném schématu sad)
.\tools\test-manifest.ps1 -Before <před.json> -After <po.json>

# přesun celé sady na jiné jméno
.\tools\test-manifest.ps1 -Before <před.json> -After <po.json> -Remap "view=astronomy"

# dělení sady na více sad: globální multiset musí sedět, přesuny se jen vypíšou
.\tools\test-manifest.ps1 -Before <před.json> -After <po.json> -AllowMoves
```

Nástroj porovnává:

- počty kontrol a pass/fail (celkem i po sadách),
- multiset normalizovaných labelů po sadách (chybějící / nové / změněné výsledkem či četností) a globálně bez sad,
- kontroly, které změnily sadu (přesuny),
- `profiles` (profil přidán/ubyl, sada v profilu přibyla/ubyla),
- `fixtures` (klíč `stage|group|pořadí`, změněná pole podpisu; `-Remap` přemapuje i `suite-start` skupinu),
- informativně změny skupiny uvnitř sady a změny `mode`.

Exit je `0` jen bez nepovolených rozdílů: `-Remap` povolí přemapování sad, `-AllowMoves` povolí jen změnu příslušnosti kontrol k sadám při shodném globálním multisetu a výsledcích, `-AllowFixtureChanges` / `-AllowProfileChanges` jsou opt-in pro budoucí etapy. Výchozí chování je striktní (exit `1` při jakémkoli rozdílu včetně fixtur a profilů).

## Ověření fáze 1

### Reprodukovatelnost manifestu (dva nezávislé běhy)

- Run 1: `.\tests\run.ps1 -Profile Full -Jobs 1` s `VLACKY_CHECK_MANIFEST` a `VLACKY_VIEW_TIMING=1`; 1025,4 s. Na tomto pomalém PC na výchozích limitech vypršely časem `play_world` (92,3 s > 90 s) a `world_store` (61,6 s > 60 s); jejich manifesty byly doplněny stejným kódem a profilem pomocí `.\tests\run.ps1 -Suite play_world,world_store -Jobs 1 -TimeoutSeconds 300` (167,5 s, PASS, `Timeout` v `results.json` = 300). Limity v kódu se neměnily.
- Run 2: `.\tests\run.ps1 -Profile Full -Jobs 1 -TimeoutSeconds 600` (1036,6 s, všech 14 sad doběhlo; jediná FAIL sada `view` kvůli dvěma známým časovým kontrolám).
- Oba běhy: 16 641 kontrol (16 639 pass, 2 fail), 14 sad, shodné `commit` = `53a7f57dfd9036bfcb75e0642bf0895b182b94ec` (HEAD při generování před commitem fáze 1; harness změny na této revizi kontroly nemění).
- První porovnání odhalilo 46 dynamických labelů, které nebyly pokryté normalizací (ID instancí uzlů, snapshoty stavu vstupu, počty aktualizací/fází/prefetchů). Pravidla byla doplněna a oba běhy pře-normalizovány ze zachycených **surových** labelů aktuální funkcí `CheckManifest.normalize_label` (bez opakování běhů; žádné kontroly se nepřesouvaly). Výsledné dva manifesty jsou shodné:
  - počty kontrol 16 641 (16 639 pass, 2 fail), rozdíl 0,
  - profily beze změn,
  - fixtury 150 záznamů před i po, shodné (včetně všech 137 záznamů `view`),
  - rozdíly sad: chybějící 0, nové 0, změněné 0; globální multiset 0; přesuny sad 0; exit 0.
- Jediná selhání jsou známá `sun+moon state pair stays fast (median <num> us, target < 50 us in release)` a `Five naked-eye planets compute in under 1 ms (median <num> us, target < 500)`.

### Počty kontrol po sadách (základní manifest)

| Sada | Kontrol | Pass | Fail | Fixtury | Surové labely |
|---|---:|---:|---:|---:|---:|
| advanced_play | 1178 | 1178 | 0 | 1 | 0 |
| building | 977 | 977 | 0 | 1 | 0 |
| continuous_erasing | 76 | 76 | 0 | 1 | 0 |
| erasing | 63 | 63 | 0 | 1 | 0 |
| loading | 50 | 50 | 0 | 1 | 0 |
| play_roads | 332 | 332 | 0 | 1 | 0 |
| play_traffic | 1126 | 1126 | 0 | 1 | 0 |
| play_world | 1085 | 1085 | 0 | 1 | 3 |
| station_placement | 47 | 47 | 0 | 1 | 0 |
| track_connections | 112 | 112 | 0 | 1 | 0 |
| view | 10648 | 10646 | 2 | 137 | 326 |
| world_input | 332 | 332 | 0 | 1 | 0 |
| world_store | 521 | 521 | 0 | 1 | 0 |
| zoom | 94 | 94 | 0 | 1 | 0 |
| **celkem** | **16641** | **16639** | **2** | **150** | **329** |

Velikost základního manifestu je 1 592 923 B (JSON bez gzipu); většinu tvoří texty labelů (10 118 unikátních normalizovaných labelů jen ve `view`; 329 surových labelů včetně delších snapshotů je uloženo kvůli dochování původního znění).

### Zapnutí manifestu nemění kontroly ani výsledky

| Sada | Bez manifestu (`Checks`, failures) | S manifestem (`Checks`, failures) |
|---|---|---|
| view | 10 648, 2 selhání (`-Suite view -Jobs 1`, 202,4 s) | 10 648, 2 selhání (run 1 i run 2; `view.json` 10 648 / 2 fail) |
| zoom | 94, 0 selhání (`-Suite zoom,station_placement -Jobs 1`) | 94, 0 selhání (run 1 i run 2) |
| station_placement | 47, 0 selhání (`-Suite zoom,station_placement -Jobs 1`) | 47, 0 selhání (run 1 i run 2) |

### Časy skupin `view`

Kompletní tabulka 69 řádků (67 pojmenovaných skupin s kontrolami + `cull_render_checks.cleanup` bez kontrol + inline `_run`) je v `view-group-timing-53a7f57d.md`. Nejdelších 10 skupin (měřeno bez manifestu, `-Jobs 1`, součet měřených úseků 179,8 s; celkový čas procesu 202,4 s včetně startu Godotu a úklidu):

| Pořadí | Skupina | ms | kontrol | podíl |
|---:|---|---:|---:|---:|
| 1 | `character_lod_checks.run` | 77164.3 | 4521 | 42.9 % |
| 2 | `boat_view_checks.run` | 10630.5 | 65 | 5.9 % |
| 3 | `painted_view_checks.run` | 10219.7 | 174 | 5.7 % |
| 4 | `cull_render_checks.run` | 7830.9 | 57 | 4.4 % |
| 5 | `_time_sky_fix_checks` | 7689.7 | 15 | 4.3 % |
| 6 | `_pointer_stick_checks` | 5038.0 | 69 | 2.8 % |
| 7 | `bridge_height_view_checks.run_quick` | 4436.5 | 156 | 2.5 % |
| 8 | `_input_stress_checks` | 4281.9 | 320 | 2.4 % |
| 9 | `_day_clock_3d_checks` | 3886.0 | 97 | 2.2 % |
| 10 | `planet_checks.run` | 3636.1 | 1891 | 2.0 % |

Podle fixtur startuje 19 pojmenovaných skupin s výchozím statickým světem (většina astronomických modulů), 1 běží před vytvořením `_world` (`bridge_height_view_checks.run_quick`) a 47 pojmenovaných skupin (48 včetně `cull_render_checks.cleanup`) už nad mutovaným sdíleným `_world`. Patnáct skupin `_world` během svého běhu mění (píší do něj nebo mění počty entit): `_day_clock_3d_checks`, `_cab_picker_checks`, `_crossing_gate_checks`, `cull_render_checks.run`, `bus_terminal_view_checks.run`, `garden_view_checks.run`, `playground_view_checks.run`, `boat_view_checks.run`, `lamp_checks.view`, `snowman_checks.view`, `walkway_crossing_view_checks.run`, `christmas_view_checks.run`, `smoke_variants_checks.run`, `_render_options_checks`, `_input_stress_checks`; inline kód `_run()` mezi skupinami navíc staví trať, vlak, auta a chodníky. Tyto skupiny jsou na pořadí závislé a při dělení potřebují vlastní/obnovenou fixturu.

### Provenience `results.json` a procesy

- Malý běh `.\tests\run.ps1 -Suite zoom,station_placement -Jobs 1` (141 kontrol, 0 selhání) zapsal `Commit`, `Dirty`, `DiffHash`, `StartedAt` (ISO UTC), `GodotVersion` (`4.7.2.stable.official.ed1daf0bf`), `TimeoutSeconds`, u sad `Timeout`, `StartOffsetSeconds`, `EndOffsetSeconds`, `Worker`, `Order`; stávající klíče zůstaly.
- `-TimeoutSeconds 300/600` se propsal do `Timeout` sad (run 1 `play_world` 90 / `world_store` 60 vs. doplňkový běh 300; run 2 600).
- Při nedostupném gitu (PATH bez `git`) vrací `Get-ResultProvenance` `Commit`/`Dirty`/`DiffHash` = `null` bez chyby.
- Stromové ukončení: při timeoutu `play_world` a `world_store` v run 1 runner použil `Stop-GodotProcessTree` (taskkill `/T /F` + ověření procesů), po doběhnutí run 1 ani později nezůstal žádný proces Godot; `results.json` měl `TimedOut: true` a běh pokračoval dalšími sadami. Stejný helper je ve `finally` při přerušení runneru. V timeoutu se navíc potvrdilo, že runner zabíjí oba procesy (console wrapper i vlastní Godot engine).

## Otevřená omezení

- Manifest zachycuje kontroly za běh daného profilu a mobilního režimu sady; `advanced_play` v Quick je smoke podmnožina plné sady a plný manifest ji nerozepisuje na jednotlivé kontroly (řeší `mode` a profiles mapa).
- Skupiny `view` jsou instrumentované pouze v testovacím kódu; produkční kód se neměnil. Inline kód v `_run()` mezi pojmenovanými skupinami je v časové tabulce jeden řádek `_run` a v manifestu skupina `_run`.
- Časování skupin je jedno měření na tomto (pomalém) PC s `-Jobs 1`; slouží pro relativní rozdělení práce, ne jako absolutní benchmark.
