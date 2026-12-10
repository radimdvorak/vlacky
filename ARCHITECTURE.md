# Architektura Vláčků

Mapa pro orientaci lidí i agentů. Udržuje se ručně: commit, který mění hranice subsystémů, přidává významný modul nebo zvyšuje `world_store.VERSION`, aktualizuje tento soubor ve stejném commitu. Nevyžaduje generátor ani CI kontrolu. Stav čtení a známé odchylky: [work/world-state.md](work/world-state.md). Audit a závěrečné vyhodnocení údržby: [work/maintenance-audit.md](work/maintenance-audit.md), [work/maintenance-v.md](work/maintenance-v.md).

## Vlastnictví dat

- **`WorldState`** (`scripts/world_state.gd`) vlastní herní data jednoho kolejiště: tratě, vlaky, stanice, předměty, stavby, výhybky, silniční vozidla, lodě, obsah silnic, potoků, jezer, krajiny a společné prostředí a pauzu. Pohledy je čtou přes DTO (`read_*`, `scan_*`).
- **Uzly `roads`, `streams`, `walkways`, `landscape`** nevlastní obsah. Drží vykreslovací cache a prostorové indexy, které se přestavují po editaci. Derivované věci (`rail_bridges`, `road_forest_active`) se neukládají. Jejich výchozí `WorldState.new()` přepisuje `Main` (`scripts/main.gd:433–452`), což hlídá `assert(model == world_state)` v `Main._ready()` i v `_ready()` všech čtyř vrstev.
- **Tři různé významy `crossings`:** železniční přejezdy jsou `WorldState.road_crossings` (uzly `Feature`), křížení silnice s kolejí `Roads.rail_crossings` a pěší přechody/lávky `Walkways.pedestrian_crossings` (u `Roads` a `Walkways` zůstávají zpětně kompatibilní vlastnosti `crossings` odkazující na tytéž kontejnery).
- **`Main`** (`scripts/main.gd`) je composition root a koordinátor editací: vytváří uzly, propojuje signály, řídí vstup a ukládání.
- **`WorldStore`** (`scripts/world_store.gd`, `VERSION := 40`) převádí svět do JSON a zpět: zápis přes dočasný soubor se zálohou `.bak`, validace a migrace. Společná hodnotová pole (prostředí, stanice, druhové vlastnosti staveb a hodnotová/odkazová pole nákladu) sdílí s `HistoryState` přes neutrální modul **`EntityState`** (`scripts/entity_state.gd`). Vzhled osob (`"look"`) a světové počítadlo (`"look_counter"`) jsou nepovinné klíče; přiřazení, migraci starých světů a referenční režim drží **`PersonLookAssign`** (`scripts/person_look_assign.gd`).
- **`HistoryState`** (`scripts/history_state.gd`) pro Zpět/Znovu drží identitu uzlů, původní `Curve2D` a živý stav simulace, ne JSON.

## Subsystémy

| Subsystém | Vstupní soubory | Kontrakty a hranice | Testovací profily |
|---|---|---|---|
| Stav světa a koordinace | `main.gd`, `world_state.gd`, `feature_kinds.gd` | `WorldState` vlastní data; `Main` koordinuje editace a poskytuje `is_editing()` a `is_pointer_busy()`. Dluh: 1 054 přímých přístupů `world._*` ve 47 souborech (dříve 1 114; privátní přesahy mezi subsystémy klesly 90 → 6) | `Full`, `Play` |
| Vstup, stavění, náhledy, pomůcky | `main.gd` (vstup, stavění), `building_aids.gd`, `road_sidewalks.gd` | Gesta a náhledy žijí v `Main`; `Toolbar` vystavuje veřejné layout dotazy (`ui_scale()`, `panel_node()`, `zoom_control()`, `music_controls()`, horní ovládací prvky); UI/overlay skripty typují `world: Node2D` | `UI`, `Quick`, `Full` |
| Geometrie: koleje, silnice, chodníky, mosty, přejezdy | `track_connections.gd`, `track_erasing.gd`, `track_repair.gd`, `rail_junction.gd`, `rail_network.gd`, `roads.gd`, `road_network.gd`, `road_geometry.gd`, `walkways.gd`, `walkway_crossings.gd`, `bridge_profile.gd` | Čistá geometrie a grafy (`Roads.rail_crossings`, `Walkways.pedestrian_crossings`). Veřejné dotazy indexů: `Roads.rail_index()` / `configure_bridge_rails()` / `crossing_snap()`, `Landscape.near_rail()`, `Walkways.path_length()`. Mřížkové průchody mají různé kontrakty rohů: neslučovat naslepo | `Railway`, `Quick`, `Full` |
| Simulace: vlaky, auta, lodě, postavičky | `train.gd`, `road_traffic.gd`, `road_car.gd`, `boat.gd`, `cargo.gd`, `figure_walks.gd`, `produce_takers.gd` | **Sdílená pravidla: vždy delegovat.** `road_traffic.gd` (2 487 řádků; cílené refaktoringy jen při konkrétních změnách či prokázaném problému, ne plošné dělení) je nejrizikovější; mezi-modulové dotazy dopravy (`capsule_gap`, `blocks`, `bind_car`, `on_crossing` aj.) a `StationHelpers.free_spot()` jsou veřejné. Sdílené měřítko (`world_scale.gd`) a geometrie brázdy (`boat_wake.gd`) bez závislosti na `view3d/` (0 preload cyklů v `scripts/` i `tests/`, v testech rozpojeno přes `tests/boat_test_support.gd`) | `Cargo`, `Play`, `Full`, `Simulation`, `Story` |
| Navigace, rezervace, kolize, indexy | `road_network.gd`, `road_traffic.gd`, `walkways.gd`, `lake_navigation.gd`, `stream_network.gd`, `road_sidewalks.gd` | Každý subsystém má vlastní index (`BUCKET` 64, `CELL` 128, `SegmentIndex` 64) | `Play`, `Simulation`, `Story`, `Full` |
| Ukládání, migrace, Zpět/Znovu | `world_store.gd`, `world_save_job.gd`, `history_state.gd`, `entity_state.gd`, `person_look_assign.gd` | `VERSION := 40`. Společné vlastnosti prostředí, stanic, staveb a nákladu (capture, apply, validate) sdílí `EntityState`; JSON migrace/struktura patří `WorldStore`, identita uzlů a živý stav `HistoryState`. Vzhled osoby je nepovinný `look` u záznamu nákladu, světové počítadlo `look_counter`; `PersonLookAssign` přiřazuje nové, migruje staré a nese referenční přepínač pro A/B | `Saving`, `Story`, `Cargo`, `view`, `Full` |
| 2D a 3D vykreslování, LOD, roční období | 2D: `landscape.gd`, `*_art.gd`, `batch_canvas.gd`. 3D: `scripts/view3d/` (`world_view.gd`, `render_options.gd`, `scenery.gd`, `infrastructure.gd`, `view_mode.gd`, `model_lod.gd`, `forest_hlod.gd`, `ground_shadows.gd`; postavičky `character_models.gd`, člověk `person_model.gd`, zvířata `animal_model.gd`), katalog vzhledů `scripts/person_looks.gd` a přiřazení/ukládání `scripts/person_look_assign.gd`, sdíleně `device_profile.gd`, `weather.gd` | `WorldView` vlastní izolovanou instanční konfiguraci `options: RenderOptions` (0 globálních mutable přepínačů; herní profil `"gameplay"` je oddělený od historického diagnostického `"tablet"`). `forest_hlod.gd` (140 řádků) obsahuje pouze aktivní HLOD v2 (zamítnutý HLOD v1 odstraněn v IV-D). `WorldView` čte geometrii a entity přes `WorldState` DTO; `view_mode.gd` typuje `world: Node2D`. Podpis přestavby bez živého stavu. Modelová cache člověka drží tvary (look × LOD × čepice) a barevné varianty s LRU stropem; `WorldState.generation` uvolní cache při resetu/novém světě. Renders s `model_lod_enabled = true` | `UI`, `Full` (sada `view`), `view_test.gd`, `character_lod_checks.gd` |
| UI a nástroje | `toolbar.gd`, `ui/icons.gd`, `vehicle_controls.gd`, `selection_hint.gd`, `cab_picker.gd` | Velké dotykové nástroje nezávislé na kameře. Shodné skupiny staveb sdílí `feature_kinds.gd`, klíče ikon jsou konstanty v `ui/icons.gd` | `UI`, `Full` |
| Diagnostika, aktualizace, platformy | `scripts/updates/*`, `scripts/diagnostics/crash_reports.gd`, `addons/` (Sentry), `server/upload-worker/` | Ověřování podpisů a SHA-256, souhlas rodičů. Testy v `world_input_test.gd` (`crash_report_checks`, `update_checks`) | `UI`, `Quick`, `Full` |

## Mapa `scripts/main.gd` (6 506 řádků)

| Řádky | Odpovědnost |
|---|---|
| 1–418 | Stav, konstanty, kompatibilní gettery do `world_state` (zachovat, dokud moduly čtou `world._*`) |
| 419–606 | `_ready()`: composition root, injekce `model` + `assert`, signály |
| 607–856 | Ukládání, `is_editing()`, `is_pointer_busy()`, autosave, `_process()` |
| 857–1963 | Vstup a gesta (`_begin_interaction`, `_move_interaction`, `_end_interaction`) |
| 1964–3168 | Mřížka, silnice, auta, voda, lodě, mola, chodníky |
| 3169–3722 | Přenášení nákladu a přání postaviček |
| 3723–4058 | Zastávky, houkání, svátky, počasí, sezóna, audio, nastavení |
| 4059–4701 | Stavby na trati, vagony, postavičky, historie Zpět/Znovu |
| 4702–5146 | Ruční stanice, kamera, kino, běh na pozadí, nový svět |
| 5147–6132 | Mazání, kreslení a opravy tratí (deleguje na `track_*.gd`, `rail_*.gd`) |
| 6133–6210 | `_draw()`: jen overlay (mřížka, přichycení) |
| 6211–6505 | Veřejná fasáda `request_*` pro 3D a hru (`request_vehicle_drive`, `request_boat_drive`, `request_play_tap`, `request_figure_move`, `request_vehicle_speed`) |

## Invarianty

- `WorldView` čte geometrii a entity přes DTO z `WorldState` (prostředí přímo z `WorldState`, UI/kameru řeší `view_mode.gd` nad `Main`); živý stav (vrata, závory) je mimo podpis přestavby 3D.
- DTO a záznamy jsou `RefCounted` bez odkazů na uzly; vracená data jsou kopie a jejich změna nesmí změnit hru.
- `PayloadPose.height` u opory nese výšku jejího povrchu v metrech. Model i kamera sdílejí kotvu na opoře nebo sedadle v `WorldView`. Do kamery se přenáší měřítko a náklon usazeného zvířete, výskok animuje model.
- `ModelLOD` sdílí zvířecí mesh a materiál podle druhu a úrovně LOD. Bez vzdálenostního LOD používá zvíře stejnou šablonu LOD 0. Změna `WorldState.generation` uvolní šablony. 2D portréty kreslí `character_art.gd`.
- Pohledy mění hru jen přes příkazy `Main.request_*`; neplatný příkaz vrací `false`.
- ID záznamů jsou stabilní během života entity, včetně Zpět/Znovu.
- Derivované cache se neserializují. `WorldStore.VERSION` se mění jen spolu s migrací a aktualizací tohoto souboru.
- Vypnutí pohledu nesmí skrýt simulační entity ani zastavit simulaci; kamera patří konkrétnímu pohledu.
- Testy nikdy nenačítají ani nepřepisují `user://world.json`.

## Kam sáhnout při změně

| Změna | Kde |
|---|---|
| Nová stavba nebo objekt | Chování `scripts/<název>.gd`; 2D kresba `scripts/<název>_art.gd`; 3D a LOD `scripts/view3d/` (sdílené modely a skupiny); nástroj v `toolbar.gd`, ikona v `ui/icons.gd`; ukládání v `world_store.gd` a `history_state.gd`; roční období ve 2D i 3D (checklist: [docs/dev/release-and-hygiene.md](docs/dev/release-and-hygiene.md)) |
| Nové ukládané pole | Sdílené hodnotové pole (stanice, stavba, postavička, prostředí): `entity_state.gd` (capture, apply, validate); JSON-only / migrace: `world_store.gd` (`VERSION`, `_upgrade`); živý stav / identita: `history_state.gd`; paritní test v `tests/world_store_test.gd` (starý save, reload, Zpět/Znovu, validace) |
| Pravidlo dopravy nebo chodníků | `road_traffic.gd`, `walkways.gd`, `road_sidewalks.gd`. Sdílené pravidlo: delegovat; profily `Full` a `Play` |
| Nový 3D detail | `view3d/scenery.gd` nebo `model_lod.gd`; drobnost s `distance_detail`; hodnota měnící se za běhu jako živá hodnota |
| Nový příkaz z pohledu | `Main.request_*` (`main.gd` 6211–6505), který volá `WorldState` |

## Bezpečnostní izolace nástrojů a archiv

- `tools/upload_probe.gd` před `add_child(uploader)` izoluje `config_path`, `queue_directory` i `legacy_credentials_path` do vlastní dočasné složky mimo `user://` a `res://` (bez průchodu přes symlinky/junctions) a po doběhnutí i v `_exit_tree()` ji uklidí (oprava A12, pokryta regresním testem `_upload_probe` + `_upload_probe_profile`).
- `archive/historical-probes/` (pod `archive/.gdignore`, mimo import Godotu) uchovává 29 jednorázových historických sond a capture skriptů bez aktivních volajících; postup obnovení z revize `559a07f` je v [archive/README.md](archive/README.md).
