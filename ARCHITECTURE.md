# Architektura Vláčků

Mapa pro orientaci lidí i agentů. Udržuje se ručně: commit, který mění hranice subsystémů, přidává významný modul nebo zvyšuje `world_store.VERSION`, aktualizuje tento soubor ve stejném commitu. Nevyžaduje generátor ani CI kontrolu. Stav čtení a známé odchylky: [work/world-state.md](work/world-state.md). Audit: [work/maintenance-audit.md](work/maintenance-audit.md) (sekce 3–4).

## Vlastnictví dat

- **`WorldState`** (`scripts/world_state.gd`) vlastní herní data jednoho kolejiště: tratě, vlaky, stanice, předměty, stavby, výhybky, silniční vozidla, lodě, obsah silnic, potoků, jezer, krajiny a společné prostředí a pauzu. Pohledy je čtou přes DTO (`read_*`, `scan_*`).
- **Uzly `roads`, `streams`, `walkways`, `landscape`** nevlastní obsah. Drží vykreslovací cache a prostorové indexy, které se přestavují po editaci. Derivované věci (`rail_bridges`, `road_forest_active`) se neukládají. Jejich výchozí `WorldState.new()` přepisuje `Main` (`scripts/main.gd:433–448`).
- **`Main`** (`scripts/main.gd`) je composition root a koordinátor editací: vytváří uzly, propojuje signály, řídí vstup a ukládání.
- **`WorldStore`** (`scripts/world_store.gd`, `VERSION := 40`) převádí svět do JSON a zpět: zápis přes dočasný soubor se zálohou `.bak`, validace a migrace.
- **`HistoryState`** (`scripts/history_state.gd`) pro Zpět/Znovu drží identitu uzlů a živý stav, ne JSON.

## Subsystémy

| Subsystém | Vstupní soubory | Kontrakty a hranice | Testovací profily |
|---|---|---|---|
| Stav světa a koordinace | `main.gd`, `world_state.gd` | `WorldState` vlastní data; `Main` koordinuje editace. Dluh: 1 114 přímých přístupů `world._*` ve 46 souborech (audit A2) | `Full`, `Play` |
| Vstup, stavění, náhledy, pomůcky | `main.gd` (vstup, stavění), `building_aids.gd`, `road_sidewalks.gd` | Gesta a náhledy žijí v `Main`; pomůcky a chodníky čtou `world._*` | `UI`, `Quick`, `Full` |
| Geometrie: koleje, silnice, chodníky, mosty, přejezdy | `track_connections.gd`, `track_erasing.gd`, `track_repair.gd`, `rail_junction.gd`, `rail_network.gd`, `roads.gd`, `road_network.gd`, `road_geometry.gd`, `walkways.gd`, `walkway_crossings.gd`, `bridge_profile.gd` | Čistá geometrie a grafy. Mřížkové průchody mají různé kontrakty rohů: neslučovat naslepo | `Railway`, `Quick`, `Full` |
| Simulace: vlaky, auta, lodě, postavičky | `train.gd`, `road_traffic.gd`, `road_car.gd`, `boat.gd`, `cargo.gd`, `figure_walks.gd`, `produce_takers.gd` | **Sdílená pravidla: vždy delegovat.** `road_traffic.gd` (2 442 řádků) je nejrizikovější. Sdílené měřítko a geometrie brázdy žijí v `world_scale.gd` a `boat_wake.gd` bez závislosti na `view3d/` | `Cargo`, `Play`, `Full`, `Simulation`, `Story` |
| Navigace, rezervace, kolize, indexy | `road_network.gd`, `road_traffic.gd`, `walkways.gd`, `lake_navigation.gd`, `stream_network.gd`, `road_sidewalks.gd` | Každý subsystém má vlastní index (`BUCKET` 64, `CELL` 128, `SegmentIndex` 64) | `Play`, `Simulation`, `Story`, `Full` |
| Ukládání, migrace, Zpět/Znovu | `world_store.gd`, `world_save_job.gd`, `history_state.gd` | `VERSION := 40`. Nové pole se ručně zapisuje na 5–7 místech (capture, restore, validate, migrate, undo) | `Saving`, `Story`, `Full` |
| 2D a 3D vykreslování, LOD, roční období | 2D: `landscape.gd`, `*_art.gd`, `batch_canvas.gd`. 3D: `scripts/view3d/` (`world_view.gd`, `scenery.gd`, `infrastructure.gd`, `view_mode.gd`, `model_lod.gd`, `forest_hlod.gd`, `ground_shadows.gd`) | `WorldView` čte geometrii a entity přes `WorldState` DTO a přímo stav prostředí; `view_mode.gd` navíc čte části `Main` (kamera, UI, ovládání). Podpis přestavby bez živého stavu. Renders s `model_lod_enabled = true` | `UI`, `Full` (sada `view`), `view_test.gd`, `character_lod_checks.gd` |
| UI a nástroje | `toolbar.gd`, `ui/icons.gd`, `vehicle_controls.gd`, `selection_hint.gd`, `cab_picker.gd` | Velké dotykové nástroje nezávislé na kameře. Druhy staveb jsou řetězce v ~11 souborech (audit A7) | `UI`, `Full` |
| Diagnostika, aktualizace, platformy | `scripts/updates/*`, `scripts/diagnostics/crash_reports.gd`, `addons/` (Sentry), `server/upload-worker/` | Ověřování podpisů a SHA-256, souhlas rodičů. Testy v `world_input_test.gd` (`crash_report_checks`, `update_checks`) | `UI`, `Quick`, `Full` |

## Mapa `scripts/main.gd` (6 466 řádků)

| Řádky | Odpovědnost |
|---|---|
| 1–418 | Stav, konstanty, kompatibilní gettery do `world_state` (zachovat, dokud moduly čtou `world._*`) |
| 419–603 | `_ready()`: composition root, injekce `model`, signály |
| 604–839 | Ukládání, autosave, `_process()` |
| 840–1946 | Vstup a gesta (`_begin_interaction`, `_move_interaction`, `_end_interaction`) |
| 1947–3147 | Stavění silnic, aut, vody, mol, lodí, chodníků |
| 3148–3700 | Náklad, přání, nakládání |
| 3701–4033 | Prostředí, počasí, sezóna, audio, vzhled |
| 4034–4672 | Stavby, mosty, tunely, vagony, postavy, historie |
| 4673–5106 | Stanice, kamera, kino, hranice, reset |
| 5107–6095 | Kreslení a editace tratí (deleguje na `track_*.gd`, `rail_*.gd`) |
| 6096–6192 | `_draw()`: jen overlay (mřížka, snap) |
| 6193–6466 | Veřejná fasáda `request_*` pro 3D a hru (např. `request_train_action`, `request_switch_toggle`, `request_road_vehicle_action`) |

## Invarianty

- `WorldView` čte geometrii a entity přes DTO z `WorldState` (prostředí přímo z `WorldState`, UI/kameru řeší `view_mode.gd` nad `Main`); živý stav (vrata, závory) je mimo podpis přestavby 3D.
- DTO a záznamy jsou `RefCounted` bez odkazů na uzly; vracená data jsou kopie a jejich změna nesmí změnit hru.
- Pohledy mění hru jen přes příkazy `Main.request_*`; neplatný příkaz vrací `false`.
- ID záznamů jsou stabilní během života entity, včetně Zpět/Znovu.
- Derivované cache se neserializují. `WorldStore.VERSION` se mění jen spolu s migrací a aktualizací tohoto souboru.
- Vypnutí pohledu nesmí skrýt simulační entity ani zastavit simulaci; kamera patří konkrétnímu pohledu.
- Testy nikdy nenačítají ani nepřepisují `user://world.json`.

## Kam sáhnout při změně

| Změna | Kde |
|---|---|
| Nová stavba nebo objekt | Chování `scripts/<název>.gd`; 2D kresba `scripts/<název>_art.gd`; 3D a LOD `scripts/view3d/` (sdílené modely a skupiny); nástroj v `toolbar.gd`, ikona v `ui/icons.gd`; ukládání v `world_store.gd` a `history_state.gd`; roční období ve 2D i 3D (checklist: [docs/dev/release-and-hygiene.md](docs/dev/release-and-hygiene.md)) |
| Nové ukládané pole | `world_store.gd` (capture, restore, validate, migrate), `history_state.gd` (undo capture a apply), `VERSION` a paritní test: starý save, reload, Zpět/Znovu |
| Pravidlo dopravy nebo chodníků | `road_traffic.gd`, `walkways.gd`, `road_sidewalks.gd`. Sdílené pravidlo: delegovat; profily `Full` a `Play` |
| Nový 3D detail | `view3d/scenery.gd` nebo `model_lod.gd`; drobnost s `distance_detail`; hodnota měnící se za běhu jako živá hodnota |
| Nový příkaz z pohledu | `Main.request_*` (`main.gd` 6193–6466), který volá `WorldState` |

## Bezpečnostní izolace nástrojů

- `tools/upload_probe.gd` před `add_child(uploader)` izoluje `config_path`, `queue_directory` i `legacy_credentials_path` do vlastní dočasné složky mimo `user://` a `res://` (bez průchodu přes symlinky/junctions) a po doběhnutí i v `_exit_tree()` ji uklidí (oprava A12, pokryta regresním testem `_upload_probe` + `_upload_probe_profile`).
