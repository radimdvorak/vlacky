# Výsledky Maintenance III-B – Architektura a udržovatelnost

- **Datum:** 2026-12-07
- **Větev:** `maintenance/iii-b-architecture` (nad `main` @ `9fd56a05d427e275c692eb5e1cfe66f02be2fe6f`)
- **Stav:** dokončeno, nezávisle zrevidováno (Codex Sol 6.2 Medium, všech 6 nálezů v kódu/testech zapracováno), ověřeno plnou sadou `Full`, simulacemi, `Story`, 3D experimentem, relativním PC benchmarkem a nepublikovaným Windows release exportem; **čeká na schválení uživatele před sloučením do `main`**.
- **Formát uložených světů:** beze změny (`WorldStore.VERSION := 40`, všechny JSON klíče i migrace zachovány, bez zásahu do `user://world.json`).

---

## 1. Dokončení Maintenance III-A: kontrolní A/B měření doby `Full` a sloučení

Před sloučením III-A bylo provedeno kontrolované A/B měření na stejném PC (Godot 4.7.2, 3 workery, zahřátá cache, izolované checkouty obou revizí, bez souběžných úloh):

| Revize | Celkový čas `Full` | Kontroly | `building` | `world_input` | `play_world` | `view` | `play_traffic` |
|---|---:|---:|---:|---:|---:|---:|---:|
| `0949dd7` (`main`, po II) | **79,45 s** | 6 082 | 21,70 s | 12,90 s | 23,39 s | 18,40 s | 36,44 s |
| `9278ed3` (`III-A`) | **80,48 s** | 6 106 (+24) | 21,50 s | 12,97 s | 24,11 s | 18,73 s | 37,29 s |
| Rozdíl | **+1,03 s (+1,3 %)** | +24 | −0,20 s | +0,07 s | +0,72 s | +0,33 s | +0,85 s |

- **Závěr:** dřívější běh 110,07 s (i vypršení 30s defaultního limitu pro `building`/`world_input`) byl způsoben souběžnou zátěží PC, nikoli kódovou regresí. Limity `building = 90` a `world_input = 60` v `tests/run.ps1` odpovídají pravidlu ~3× doby jedné sady.
- Před sloučením byly doplněny schválené drobnosti: oprava mojibake v chybových hláškách ukládání (`d8be638`, `main.gd:623–624, 767–769`) a sjednocení 7 zbývajících výskytů `["bus_stop", "bus_terminal"]` přes `FeatureKinds.BUS_STOPS` (`d8262f8`).
- Větev byla sloučena fast-forward do `main` (`9fd56a0`); CI `Testy` na `main` (běh `47802395686`, opakovaný po ojedinělém transientním `2 resources still in use at exit` v `advanced_play` při 0 selháních) skončilo **zeleně** v obou jobech (`Hra (Godot, Windows)` i `Upload worker (Ubuntu)`).

---

## 2. Stav etap Maintenance III-B

| Etapa | Oblast | Commit(y) | Stav | Delegováno |
|---|---|---|---|---|
| **III-B1 (A2, A9)** | Zúžení privátních přístupů mezi subsystémy, veřejné kontrakty na vlastnících dat, typování `var world: Node2D` v UI/3D | `ee2baad` | Hotovo | Antigravity (`gemini-4-hydrogen`, High) |
| **III-B3 (A8)** | Typované instanční `scripts/view3d/render_options.gd` (+ `.uid`), odstranění 18 globálních mutable `static var` přepínačů, oddělení `"gameplay"` vs. historický `"tablet"` | `b8c3534` | Hotovo | Antigravity (`gemini-4-hydrogen`, High) |
| **III-B2 (A6)** | Paritní regresní testy před refaktorem (`489b556`) + sdílený neutrální modul `scripts/entity_state.gd` (+ `.uid`) pro `WorldStore` a `HistoryState` (`3b6e7c7`) | `489b556`, `3b6e7c7` | Hotovo | OpenCode (`deepseek-v4.1-flash`, High) |
| **Review opravy** | Zapracování všech 6 nálezů nezávislého review v kódu/testech (3× P2 + 3× P3) | `37597fc` | Hotovo | Review: Codex (`gpt-6.2-sol`, Medium); opravy: Antigravity (`gemini-4-hydrogen`, High) |

---

## 3. Přístupy `world._*`, privátní přesahy, typování a preload cykly

| Metrika (`scripts/**/*.gd`) | Po III-A (`9fd56a0`) | Po III-B (`37597fc`) | Změna |
|---|---:|---:|---|
| Přístupy `world._*` | 1 090 (46 souborů) | **1 052** (47 souborů) | **−38** (vs. 1 114 před III-A: **−62**) |
| Privátní přesahy mezi subsystémy (`world._a._b` / `_a._b`) | 90 | **6** | **−84** (odstraněny přesahy do `_roads._rail_buckets`, `landscape._rail_buckets`, `_walkways._path_lengths`, `_toolbar._*`, `_helpers._free_spot`, `_traffic._*`) |
| Typované `var world` v `scripts/` | 0 (z 27) | **11** (z 27) | **+11** (`Node2D` v UI, overlayích a `view_mode.gd`; `updater.gd` ponechán bez typu kvůli `Dictionary` mocku v `update_checks.gd:117`) |
| Preload cykly (SCC v `scripts/`) | 0 | **0** | 144 souborů, 418 hran, **0 cyklů** |
| Globální mutable `static var` konfigurační přepínače v `scripts/view3d/` | 18 (17 přepínačů + `christmas_models._evening`) | **0** | Zůstává pouze 10 interních sdílených cache meshů/materiálů/světelného pole |

### Kvalitativní přínos odstraněných závislostí (III-B1)
- **`Roads` (`scripts/roads.gd`):** `walkway_crossings.gd` již nesahá do privátních `_rail_buckets`, `_rail_segments` ani `_ensure_rails()`. Místo toho používá veřejné `configure_bridge_rails(surfaces)`, `rail_index()` (jednorázová příprava před smyčkou) + `Roads.rail_ids_at_index(index, point)` a `crossing_snap(...)`.
- **`Landscape` (`scripts/landscape.gd`):** `figure_walks.gd:404` nahradilo přímé čtení `landscape._rail_buckets` a `landscape._segments` jedním dotazem `landscape.near_rail(point, world.Track.BED_HALF)` (symetricky se `Streams.near_water()` a `Roads.near_road()`).
- **`Walkways` (`scripts/walkways.gd`):** `building_aids.gd` a `lamp.gd` používají veřejné `path_length(id)` místo `_path_lengths[...]`.
- **`Toolbar`, `StationHelpers`, `RoadTraffic`:** veřejné layout dotazy (`ui_scale()`, `panel_node()`, `zoom_control()`, `music_controls()`, horní ovládací prvky), veřejné `free_spot(...)` a veřejné mezi-modulové operace dopravy (`capsule_gap`, `blocks`, `block_offset`, `bind_car`, `clear_cars`, `on_crossing`, `crossing_reach`), při zachování zpětné kompatibility pro testy.
- **Editační pomocníky v `main.gd`:** revize potvrdila odlišná pořadí invalidace cache mezi kolejemi, silnicemi, chodníky, vodou a stavbami — záměrně nebyla zavedena žádná globální `after_edit(kind)` ani `WorldServices`.

---

## 4. Parita ukládání a historie (`scripts/entity_state.gd`, III-B2)

- **Rozdělení odpovědností:**
  - **Sdílené (`scripts/entity_state.gd`, 180 řádků):** prostředí (`evening`, `season`, `christmas`, `weather`), stanice (`automatic_departure`, `helpers`, `flag`, `small`), druhové vlastnosti staveb (`creates_water`, `open`/`door_open`, `variant`, `flag`, `swing`, `carousel`, `growth`) a hodnotová/odkazová pole nákladu (`character`, `produce`, `arrived`, `journey`, `play_time`, `home`, `trip`, `trip_stop`).
  - **JSON-only (`WorldStore`):** `VERSION := 40`, `_upgrade`, atomické ukládání + `.bak`, `appearance`, `battery_saver`, `camera`, `color_index`, vlaky (`speed_scale`, `auto_drive`, `garage`), remap aut + `stopped = true`, `occupied` mapa a strukturální validace indexů.
  - **History-only (`HistoryState`):** identita uzlů `record.node`, původní `Curve2D`, živé `Train.cars`/`processing`/rebind, živé `RoadCar` (`dwell`, `waiting_stop`, `last_stop`, `since_stop`), `Boat.processing`, `view` při resetu, `Cargo` rodič/sedadlo/chůze, živé odkazy `host`/`socket`.
  - **Odvozené cache (neserializované):** `depot.barrier`, `swing_held`/`carousel_held`, stav zahrady `_stage`/`wet`, pozice lampy v zásuvce hřiště.
- **Konkrétní zjednodušení při přidání serializované + vratné vlastnosti (např. nové boolean pole stanice nebo lampy):**
  - **Dříve:** **5 míst ve 2 velkých souborech** (`world_store.gd` 1 122 ř. — `capture`, `restore`, `validate`; `history_state.gd` 250 ř. — `capture`, `apply`) s rizikem rozchodu ukládání a Zpět/Znovu.
  - **Nyní:** **1 malý sdílený modul `scripts/entity_state.gd`** (`capture_*`, `apply_*`, `validate_*`); `WorldStore` ani `HistoryState` se u běžné hodnotové vlastnosti nemění (při nové verzi ukládání zůstává `VERSION`/`_upgrade` jen v `WorldStore`).
- **Paritní testy (`tests/world_store_test.gd`):** přibylo +78 kontrol (`315 → 393`), ověřených nejprve před refaktorem (`489b556`) a po review (`37597fc`): starší save bez novějších polí, výchozí hodnoty, mutace, save/reload, Undo/Redo se zachováním identity uzlů (`is_same`) i živých stavů (`depot.barrier`, `carousel_speed`, `swing_held`, `carousel_held`, vyčištění neplatných `home`/`trip_to`), orientace zvířátka (`"rabbit"`) na otočeném molu po načtení, živá simulace a validace neplatných hodnot (včetně `NAN`/`INF`, rozsahu houpačky a vlajky mola).

---

## 5. Typované konfigurace vykreslování (`scripts/view3d/render_options.gd`, III-B3)

- **Oddělení skutečného herního rendereru vs. historických profilů (A8):**
  - `RenderOptions.gameplay()` (`PROFILE_GAMEPLAY := "gameplay"`) reprezentuje skutečný herní renderer (`model_lod_enabled = true`, automatické malované stínové masky na změřených Android GPU, kompaktní stíny na Androidu).
  - `RenderOptions.diagnostic("tablet")` (`PROFILE_LEGACY_TABLET := "tablet"`) zachovává původní historický diagnostický profil (`model_lod_enabled = false`, bez malovaných masek, `compact_shadows = true`) a v kódu explicitně dokumentuje rozdíl oproti hernímu tabletu, takže nemění význam historických měření.
  - `ViewMode.render_profile` zůstává jako kompatibilní vlastnost nad `render_options` (`""` → `gameplay()`), takže všechny stávající CLI příkazy (`tools/experiment-3d*.ps1`, `experiments/view3d/*.gd`) dál fungují.
- **Izolace mezi instancemi:** každé `WorldView` vlastní vlastní `options: RenderOptions` (`ViewMode` předává hlubokou kopii `render_options.copy()`). Všech 17 globálních mutable `static var` přepínačů z `ModelLOD`, `Scenery`, `SurfaceDetails` a `WorldView` i `christmas_models._evening` bylo nahrazeno instančními hodnotami / klíči v cache (`christmas_models._materials` rozlišuje den/večer v klíči; `ModelLOD._pass_matches()` zahrnuje i `hlod_hysteresis`). Test v `tests/view_test.gd` ověřuje plnou izolaci dvou instancí `WorldView` i `ViewMode`.

---

## 6. Ověření: testy, simulace, rendery, PC výkon, release export a nezávislé review

### Regresní testy a simulace (finální stav `37597fc`)
- **`tests/run.ps1 -Profile Full` (14 sad, 3 workery):** **PASS — 6 206 kontrol, 0 selhání**, **80,17 s** (+100 nových kontrol oproti III-A 6 106, bez zpomalení oproti 80,48 s).
- **`tools/simulate_building.ps1 -Seeds 731,2026 -Steps 60`:** **PASS — 348 kontrol, 0 selhání**.
- **`tools/simulate_building.ps1 -Replay tests/fixtures/construction/road-middle-join.json`:** **PASS — 9 kontrol, 0 selhání**.
- **`tests/run.ps1 -Profile Story`:** **PASS — 190 kontrol, 0 selhání**, 22,40 s.
- **`tools/experiment-3d.ps1 -Test` (`experiments/view3d/smoke_test.gd`):** **PASS — 153 kontrol, 0 selhání**.
- **2D/3D rendery s `view.model_lod_enabled = true`:** `tests/view_test.gd -- --boats-only` (**64 kontrol, 0 selhání**), vizuální kontrola snímků v `%TEMP%\vlacky-iii-b3-renders\` potvrdila beze změny loďky, brázdu, vodu, louku i sezóny.
- **Metadata a čistota:** `--import` bez chyb, 2 nová unikátní `.uid` (`entity_state.gd.uid`, `render_options.gd.uid`), `git diff --check` čistý, všechny `.gd`/`.md`/`.json` UTF-8 bez BOM.

### Relativní A/B měření PC 3D výkonu (`tools/experiment-3d.ps1 -Benchmark -Fixture regular`)
Stejný PC (NVIDIA GeForce RTX 4060 Laptop GPU, OpenGL 3.3 Compatibility, 1280×720, VSync 120 Hz, Godot 4.7.2, stejný svět `regular`, ujetá vzdálenost vlaků `1805,7` a aut `4617`–`4634`):

| Režim | Metrika | `9fd56a0` (baseline) | `37597fc` (III-B) | Rozdíl |
|---|---|---:|---:|---:|
| **`overview`** | P95 / mean snímku | 8,486 / 8,332 ms | **8,430 / 8,332 ms** | −0,7 % / 0,0 % |
| **`overview`** | CPU `main_update` / `sync_camera` | 4,332 / 1,368 ms | **4,219 / 1,323 ms** | −2,6 % / −3,3 % |
| **`overview`** | Draw calls / VRAM | 458,7 / 114,1 MiB | **458,7 / 108,0 MiB** | 0,0 % / −5,3 % |
| **`cab`** | P95 / mean / CPU `main_update` | 8,431 / 8,332 / 4,306 ms | **8,436 / 8,332 / 4,260 ms** | +0,1 % / 0,0 % / −1,1 % |
| **`driver`** | P95 / mean / VRAM | 8,427 / 8,868 ms / 120,3 MiB | **8,427 / 8,332 ms / 114,2 MiB** | 0,0 % / −6,0 % / −5,1 % |
| **`2d`** | P95 / mean / draw calls | 8,404 / 8,332 ms / 531,6 | **8,413 / 8,341 ms / 531,6** | +0,1 % / +0,1 % / 0,0 % |
| Jednorázová stavba | `geometry_build_ms` (`overview` / `cab`) | 298,3 / 313,5 ms | 323,8 / 327,7 ms | +8,5 % / +4,5 % (v rámci jednorázového šumu na PC) |

- PC P95 je ve všech režimech hluboko pod PC limitem 33,3 ms (omezeno 120Hz VSync) bez regrese počtu draw callů, CPU aktualizace ani VRAM. Výsledky PC se nepřepočítávají na mobilní FPS; ověření na Galaxy Tab A7 a Moto G73 je po dohodě přesunuto do Maintenance IV/V.

### Nepublikovaný release export (Windows)
- `Godot --headless --export-release "Windows"` do `%TEMP%\vlacky-iii-b-release-*`: **exit 0**, výsledný `vlacky.exe` (109 280 256 B), testovací spuštění `--headless --quit-after 30` skončilo čistě s **0 B na stderr** (žádná chyba chybějícího zdroje ani `assert` vedlejšího efektu). Dočasná složka uklizena, nic nepublikováno.

### Nezávislé review (Codex Sol 6.2 Medium, `readOnly: true`, `9fd56a0..3b6e7c7`)
- **Nálezy:** **0 P1**, **3 P2**, **4 P3** — všechny zapracovány v `37597fc` (a aktualizace `ARCHITECTURE.md` v závěrečném commitu):
  - **P2 (`world_store.gd:363`):** `character_kind` se nově nastavuje před `add_child()` / `place()`, aby `_rest_rotation()` správně kompenzovalo natočení rodiče u zvířátek (ověřeno novým testem králíka na otočeném molu).
  - **P2 (`walkway_crossings.gd:651`):** příprava železničního indexu (`Roads.rail_index()`) přesunuta jednou před smyčku `_rail_supports()` (bez opakovaného `_ensure_rails()` na každý konec koleje).
  - **P2 (`history_state.gd:33,171`, `world_store.gd:376`):** `world._all_stations()` se kopíruje jednou před smyčkou `cargo`.
  - **P3:** doplněno `hlod_hysteresis` do `_pass_matches()` / `_start_matches()` v `model_lod.gd` (+ test v `painted_view_checks.gd`), upřesněn pre-init kontrakt `render_profile` v `view_mode.gd`, rozšířeny živé i validační kontroly v `world_store_test.gd`, aktualizována `ARCHITECTURE.md`.

---

## 7. Otevřená rizika, odložené body a doporučení k Maintenance III-C

### Otevřená rizika a neověřené body
1. **Fyzická zařízení (Galaxy Tab A7, Moto G73):** momentálně nedostupná; ověření herního 3D výkonu (`P95 ≤ 40 ms` / `≤ 33,3 ms`) a ruční kontrola na tabletu/telefonu jsou přesunuty do Maintenance IV/V.
2. **Release export bez grafického okna:** ověřen headless start a export bez chyb; plný vizuální běh release buildem na Windows/Androidu ověřit před příštím vydáním.
3. **Historické experimentální skripty (`comparison.gd`, `forest_hlod_probe.gd`, `*_capture.gd`):** staticky migrované a prověřené review Codexem (0 zbývajících odkazů na odstraněné `static var`), ale z experimentů běžel živě `experiment-3d.ps1 -Test` a `-Benchmark -Fixture regular` (nikoli ruční capture sondy).
4. **Odložené do Maintenance IV:** rozhodnutí o HLOD v1 (`forest_hlod.gd` / `forest_hlod_probe.gd`), starší testovací cyklus `tests/boat_checks.gd ↔ tests/boat_stream_checks.gd`, a došetření občasného CI `2 resources still in use at exit` v `advanced_play` (pravděpodobně souběh ukončení s asynchronním vláknem).

### Doporučení k Maintenance III-C
**Nedoporučuji pouštět plošné Maintenance III-C (dělení `road_traffic.gd` a `main.gd`) jako samostatný refaktoring bez konkrétní herní změny.**

- **Proč:** po Maintenance III-A a III-B jsou hlavní architektonické překážky pro člověka i AI odstraněny (0 preload cyklů, 0 globálních mutable přepínačů rendereru, `EntityState` pro paritu ukládání a historie, pokles privátních přesahů `90 → 6`, přesná mapa `ARCHITECTURE.md` a stabilní rychlá sada `Full`).
- **Poměr přínos / riziko:** `road_traffic.gd` je nejrizikovější část simulace (vrstvená pravidla přednosti, předjíždění a přejezdů, navíc s existujícím otevřeným problémem `car_stalled` v `PLAN.md`) a aktuálně nemáme k dispozici tablety/telefony pro dlouhodobé ověření. Mechanické rozsekání `road_traffic.gd` nebo `main.gd` jen kvůli počtu řádků přináší vyšší regresní riziko než reálný zisk pro vývoj.
- **Doporučený další krok:** po schválení a sloučení III-B přeskočit plošné III-C a přejít rovnou do **Maintenance IV** (hygiena a úklid experimentů/sond, rozhodnutí o HLOD v1, testovací cyklus `boat_checks`, `upload-worker` `devDependencies`, úklid přechodových wrapperů, a ověření na A7/Moto G73 jakmile budou dostupná). Čisté pomocníky z `road_traffic.gd` a `main.gd` vyčleňovat až cíleně při skutečných úpravách jejich funkcí.
