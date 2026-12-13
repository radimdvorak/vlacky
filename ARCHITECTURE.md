# Architektura Vláčků

Mapa pro orientaci lidí i agentů. Udržuje se ručně: commit, který mění hranice subsystémů, přidává významný modul nebo zvyšuje `world_store.VERSION`, aktualizuje tento soubor ve stejném commitu. Nevyžaduje generátor ani CI kontrolu. Stav čtení a známé odchylky: [work/world-state.md](work/world-state.md). Audit a závěrečné vyhodnocení údržby: [work/maintenance-audit.md](work/maintenance-audit.md), [work/maintenance-v.md](work/maintenance-v.md).

## Vlastnictví dat

- **`WorldState`** (`scripts/world_state.gd`) vlastní herní data jednoho kolejiště: tratě, vlaky, stanice, předměty, stavby, výhybky, silniční vozidla, lodě, obsah silnic, potoků, jezer, krajiny a společné prostředí a pauzu. Pohledy je čtou přes DTO (`read_*`, `scan_*`).
- **Uzly `roads`, `streams`, `walkways`, `landscape`** nevlastní obsah. Drží vykreslovací cache a prostorové indexy, které se přestavují po editaci. Derivované věci (`rail_bridges`, `road_forest_active`) se neukládají. Jejich výchozí `WorldState.new()` přepisuje `Main` (`scripts/main.gd:433–452`), což hlídá `assert(model == world_state)` v `Main._ready()` i v `_ready()` všech čtyř vrstev.
- **Tři různé významy `crossings`:** železniční přejezdy jsou `WorldState.road_crossings` (uzly `Feature`), křížení silnice s kolejí `Roads.rail_crossings` a pěší přechody/lávky `Walkways.pedestrian_crossings` (u `Roads` a `Walkways` zůstávají zpětně kompatibilní vlastnosti `crossings` odkazující na tytéž kontejnery).
- **`Main`** (`scripts/main.gd`) je composition root a koordinátor editací: vytváří uzly, propojuje signály, řídí vstup a ukládání.
- **`WorldStore`** (`scripts/world_store.gd`, `VERSION := 42`) převádí svět do JSON a zpět: zápis přes dočasný soubor se zálohou `.bak`, validace a migrace. Společná hodnotová pole (prostředí, stanice, druhové vlastnosti staveb a hodnotová/odkazová pole nákladu) sdílí s `HistoryState` přes neutrální modul **`EntityState`** (`scripts/entity_state.gd`). Odpočet automatického střídání období (`season_auto_remaining`) patří jen do JSON světa, nikdy do snímků Zpět/Znovu. Vzhled osob (`"look"`) a světové počítadlo (`"look_counter"`) jsou nepovinné klíče; přiřazení, migraci starých světů a referenční režim drží **`PersonLookAssign`** (`scripts/person_look_assign.gd`).
- **`HistoryState`** (`scripts/history_state.gd`) pro Zpět/Znovu drží identitu uzlů, původní `Curve2D` a živý stav simulace, ne JSON.

## Subsystémy

| Subsystém | Vstupní soubory | Kontrakty a hranice | Testovací profily |
|---|---|---|---|
| Stav světa a koordinace | `main.gd`, `world_state.gd`, `feature_kinds.gd` | `WorldState` vlastní data; `Main` koordinuje editace a poskytuje `is_editing()` a `is_pointer_busy()`. Dluh: 1 054 přímých přístupů `world._*` ve 47 souborech (dříve 1 114; privátní přesahy mezi subsystémy klesly 90 → 6) | `Full`, `Play` |
| Vstup, stavění, náhledy, pomůcky | `main.gd` (vstup, stavění), `building_aids.gd`, `road_sidewalks.gd` | Gesta a náhledy žijí v `Main`; `Toolbar` vystavuje veřejné layout dotazy (`ui_scale()`, `panel_node()`, `zoom_control()`, `music_controls()`, horní ovládací prvky); UI/overlay skripty typují `world: Node2D` | `UI`, `Quick`, `Full` |
| Geometrie: koleje, silnice, chodníky, mosty, přejezdy | `track_connections.gd`, `track_erasing.gd`, `track_repair.gd`, `rail_junction.gd`, `rail_network.gd`, `roads.gd`, `road_network.gd`, `road_geometry.gd`, `walkways.gd`, `walkway_crossings.gd`, `bridge_profile.gd` | Čistá geometrie a grafy (`Roads.rail_crossings`, `Walkways.pedestrian_crossings`). Veřejné dotazy indexů: `Roads.rail_index()` / `configure_bridge_rails()` / `crossing_snap()`, `Landscape.near_rail()`, `Walkways.path_length()`. Mřížkové průchody mají různé kontrakty rohů: neslučovat naslepo | `Railway`, `Quick`, `Full` |
| Simulace: vlaky, auta, lodě, postavičky | `train.gd`, `road_traffic.gd`, `road_car.gd`, `boat.gd`, `cargo.gd`, `figure_walks.gd`, `produce_takers.gd` | **Sdílená pravidla: vždy delegovat.** `road_traffic.gd` (2 487 řádků; cílené refaktoringy jen při konkrétních změnách či prokázaném problému, ne plošné dělení) je nejrizikovější; mezi-modulové dotazy dopravy (`capsule_gap`, `blocks`, `bind_car`, `on_crossing` aj.) a `StationHelpers.free_spot()` jsou veřejné. Sdílené měřítko (`world_scale.gd`) a geometrie brázdy (`boat_wake.gd`) bez závislosti na `view3d/` (0 preload cyklů v `scripts/` i `tests/`, v testech rozpojeno přes `tests/boat_test_support.gd`) | `Cargo`, `Play`, `Full`, `Simulation`, `Story` |
| Navigace, rezervace, kolize, indexy | `road_network.gd`, `road_traffic.gd`, `walkways.gd`, `lake_navigation.gd`, `stream_network.gd`, `road_sidewalks.gd` | Každý subsystém má vlastní index (`BUCKET` 64, `CELL` 128, `SegmentIndex` 64) | `Play`, `Simulation`, `Story`, `Full` |
| Ukládání, migrace, Zpět/Znovu | `world_store.gd`, `world_save_job.gd`, `history_state.gd`, `entity_state.gd`, `person_look_assign.gd` | `VERSION := 42`. Společné vlastnosti prostředí (včetně `season_auto` a `season_auto_minutes`), stanic, staveb a nákladu (capture, apply, validate) sdílí `EntityState`; `season_auto_remaining` ukládá jen `WorldStore` a automatický přechod období nevzniká krokem historie — pole prostředí, které krok beze změny zachovává, si Zpět/Znovu při obnově nechá živé (`Main._apply_history_state`; totéž platí pro Znovu kroků bez prostředí — tahu, mazání a spoje); JSON migrace/struktura patří `WorldStore`, identita uzlů a živý stav `HistoryState`. Vzhled osoby je nepovinný `look` u záznamu nákladu, světové počítadlo `look_counter`; `PersonLookAssign` přiřazuje nové, migruje staré a nese referenční přepínač pro A/B | `Saving`, `Story`, `Cargo`, `view`, `Full` |
| 2D a 3D vykreslování, LOD, roční období | 2D: `landscape.gd`, `*_art.gd`, `batch_canvas.gd`. 3D: `scripts/view3d/` (`world_view.gd`, `render_options.gd`, `scenery.gd`, `infrastructure.gd`, `view_mode.gd`, `model_lod.gd`, `forest_hlod.gd`, `ground_shadows.gd`; postavičky `character_models.gd`, člověk `person_model.gd`, zvířata `animal_model.gd`), katalog vzhledů `scripts/person_looks.gd` a přiřazení/ukládání `scripts/person_look_assign.gd`, sdíleně `device_profile.gd`, `weather.gd` | `WorldView` vlastní izolovanou instanční konfiguraci `options: RenderOptions` (0 globálních mutable přepínačů; herní profil `"gameplay"` je oddělený od historického diagnostického `"tablet"`). `forest_hlod.gd` (140 řádků) obsahuje pouze aktivní HLOD v2 (zamítnutý HLOD v1 odstraněn v IV-D). `WorldView` čte geometrii a entity přes `WorldState` DTO; `view_mode.gd` typuje `world: Node2D`. Podpis přestavby bez živého stavu. Modelová cache člověka drží tvary (look × LOD × čepice) a barevné varianty s LRU stropem; `WorldState.generation` uvolní cache při resetu/novém světě. Renders s `model_lod_enabled = true` | `UI`, `Full` (sada `view`), `view_test.gd`, `character_lod_checks.gd` |
| UI a nástroje | `toolbar.gd`, `ui/icons.gd`, `vehicle_controls.gd`, `selection_hint.gd`, `cab_picker.gd` | Velké dotykové nástroje nezávislé na kameře. Shodné skupiny staveb sdílí `feature_kinds.gd`, klíče ikon jsou konstanty v `ui/icons.gd` | `UI`, `Full` |
| Diagnostika, aktualizace, platformy | `scripts/updates/*`, `scripts/diagnostics/crash_reports.gd`, `addons/` (Sentry), `server/upload-worker/` | Ověřování podpisů a SHA-256, souhlas rodičů. Testy v `world_input_test.gd` (`crash_report_checks`, `update_checks`) | `UI`, `Quick`, `Full` |

## Animace postaviček

Chůze postaviček ve 3D pohledu má jeden společný animační stav a tři přípustné vykreslovací techniky; když žádná bezpečná technika není k dispozici, zůstává statický model. Ve skutečné hře je animace ve výchozím stavu zapnutá s automatickou volbou techniky (`RenderOptions.gameplay()` nastaví oběma skupinám `auto`); diagnostické profily ji mají vypnutou a produkční kresba je pak přesně jako bez animace. Vertex shader zůstává preferovanou technikou na kompatibilních zařízeních; pevné části jsou rozhodnutím uživatele dlouhodobý kompatibilní fallback (funkčně ověřený prototyp VI-A2 na Moto G73) a kosterní animace zůstává možnou budoucí hlavní technikou. Strop současně animovaných postaviček je konfigurovatelný (`RenderOptions.person_walk_max_animated`, kroky 0/8/16/32, normalizace `PersonWalk.normalize_animated_limit`, výchozí limit podle zařízení z `DeviceProfile.default_walk_limit` (Galaxy Tab A7: 16, ostatní: 32); tvrdý strop `PersonWalk.MAX_ANIMATED_LIMIT = 32` zůstává konstantou a limit 0 je ekvivalentní vypnuté animaci včetně pečení UV2); stíny nohou pevných částí zůstávají zapnuté, jejich vypnutí je jen budoucí výkonnostní kandidát.

- **Společný stav (`scripts/view3d/person_walk.gd`):** `PersonWalk` je jediným vlastníkem stavu na postavičku — fáze ze `walk_distance` a kroku `STRIDE_3D` (0,35 m), síla animace a její náběh/doběh, sloty se stropem a minimální dobou držení, rozpad vyřazené postavičky a brána LOD 0/1 (LOD 2 a stojící postavičky mají jeden mesh a jeden draw call). Výstupem pro vykreslení je jen `swing` (a síla), počítaný tvarem profilu `cubic` z `swing_for` (výchozí profil přijatý ve VI-A3, společný shaderu i pevným částem; `baseline`/`flat` zůstávají přepínatelné přes `RenderOptions.person_gait_profile` a platí jen při zapnuté animaci). Výběr nejbližších animovaných postaviček s efektivním stropem (podle zařízení 16 nebo 32) a hysterezí běží v jediném průchodu `WorldView._refresh_walk_slots` (`scripts/view3d/world_view.gd`) nad tímto stavem a je sdílený všemi technikami; pravidla kontaktu se zemí (`body_drop`, snížení rámu o `ground_lift` a pohup úměrně síle) žijí v `PersonWalk`/`WorldView`, ne v technikách. Simulace ani DTO (`PayloadPose`) o technice nic nevědí.
- **Rozhraní techniky:** malý objekt se čtyřmi metodami nad stavem postavičky `st` (stav vlastní `PersonWalk`, technika ho jen čte a pro svůj aplikační stav zapisuje) — `attach(st, model, plain_material)`, `apply(st, model, swing)`, `release(st, model, plain_material)`, `is_rendered(st, model)` plus teardown `destroy(st, model)` (shader přímo ničí instanci, výměna jen pro živý model; viz vnitřní třídy `Technique`/`ShaderTechnique`/`RigidTechnique` v `person_walk.gd`). Shaderová technika (instance uniform plus výměna instance kvůli slotům) i pevné části (tělo + dvě nohy, pivoty kyčlí, standardní materiál) jsou dvě implementace; hierarchie navíc ani registr neexistují. Budoucí kosterní technika zapadne do stejného rozhraní bez změny stavu.
- **Volba techniky podle schopností:** jediná čistá funkce `PersonWalk.pick_technique(requested, powervr_required)` → NONE / SHADER / RIGID: požádaná technika → je-li na zařízení nebezpečná (shader na PowerVR workaround, dokud `POWERVR_VARIANT_VERIFIED = false`; VLACKY-5), pak pevné části → jinak NONE. `RenderOptions.person_walk_request` (`scripts/view3d/render_options.gd`) drží jen požadavek `"off"` (výchozí) / `"auto"` / `"shader"` / `"rigid"`; volají ji `WorldView._walk_technique()` (živá technika) a druhé volání `ModelLOD._walk_on()` (`scripts/view3d/model_lod.gd`), které podle téhož rozhodnutí peče UV2 do šablon. Pořadí fallbacku: **shader → pevné části → statický model**; budoucí kostra může být hlavní technikou a shader i pevné části zůstanou fallbacky.
- **Zdroj pravdy končetin (`scripts/view3d/person_rig.gd`):** kódy částí v UV2.x (tělo, noha L/P, ruka L/P, polovina sukně/kabátu L/P), pivoty kyčlí a ramen, amplitudy a jediná `limb_transform(part, swing)`; pečená váha je UV2.y z `person_model.gd`. Shader si konstanty dosazuje z tohoto zdroje placeholders (`%HIP_PIVOT_ZPOS%` apod. v `world_view.gd`) a je GLSL kopií `limb_transform` + `PersonWalk.body_drop`; pevné části berou rozdělení meshe a pivoty odtud a budoucí kostra může namapovat kód části na index kosti a UV2.y na váhu kosti.
- **Bez samostatného katalogu:** obě techniky se odvozují ze stejného cacheovaného meshe varianty (`model_lod.gd`, LRU 540 beze změny klíčů — sdílená geometrie, sezónní oblečení). Pevné části človíčků i zvířátek sdílejí jednu odvozenou cache (`RIGID_CACHE_LIMIT` 64, klíč je zdrojový mesh, záznam nese skupinu). Položku připíná živý držitel kterékoli skupiny; uvolní se při zneplatnění šablony, FIFO vyřazení nebo resetu, u připnuté se uvolnění odloží a dokončí při odpojení posledního držitele. Samotné odpojení nebo `forget` položku nemaže (mesh se nedělí znovu). Přepnutí techniky jedné skupiny nemaže položky druhé.

Vstupní body: stav a techniky `scripts/view3d/person_walk.gd`, rig `scripts/view3d/person_rig.gd`, pečení UV2 `scripts/view3d/person_model.gd` + `scripts/view3d/model_lod.gd`, požadavek `scripts/view3d/render_options.gd`, výběr slotů a materiál `scripts/view3d/world_view.gd`. Kontroly: `tests/character_lod_checks.gd` (sada `view`).

**Zvířata (VI-C)** využívají stávající `PersonWalk` v LOD 0/1. `RenderOptions.animal_walk_request` má výchozí hodnotu `off` a pro volbu techniky používá `PersonWalk.pick_technique`.

**Společná pravidla obou skupin:**

- Jeden efektivní limit (`person_walk_max_animated`, název zůstal kvůli kompatibilitě) a jeden výběr nejbližších. Do obsazení se počítá shader, pevné části i dobíhající držitelé. Žádné kvóty po skupinách. Limit 0 vypne obě skupiny včetně pečení UV2.
- Shaderový uniformní blok patří instanci až do jejího zničení. Na konci syncu i LOD průchodu platí fyzické instance ≤ shaderoví držitelé ≤ limit (`PersonWalk.physical_shader_instances()`, omezená diagnostická evidence). Hra má jediný `WorldView`; rozpočet se mezi pohledy nesčítá. Další souběžný 3D pohled by ho musel řešit znovu.
- Změna účinné techniky přestaví jen modely dotčené skupiny a zachová jejich LOD. Dokud změna čeká na `sync()` (návrat z mapy), LOD hook sloty nevybírá.
- Korekce výšky chůze se ukládá jen tam, kde ji umístění použilo (cestující ve vozidle ji nemají).

`animal_model.gd` zapisuje do UV2 značky dílků. `animal_rig.gd` určuje pivoty a pohyb a `animal_walk.gd` jej kreslí vertex shaderem nebo pevnými částmi z cache. Fáze vychází z `PayloadPose.walk_distance`. Čtyři druhy při animované chůzi na volném terénu kompenzují původní pohup podle vykreslené síly. Králíček si zachovává odskok. Cestující a zvířátka na podložkách uvolňují slot ihned. Podrobnosti jsou v [Character Art VI-C](work/character-art-vi-c.md).

## Mapa `scripts/main.gd` (6 754 řádků)

| Řádky | Odpovědnost |
|---|---|
| 1–437 | Stav, konstanty, kompatibilní gettery do `world_state` (zachovat, dokud moduly čtou `world._*`) |
| 438–632 | `_ready()`: composition root, injekce `model` + `assert`, signály |
| 633–885 | Ukládání, `is_editing()`, `is_pointer_busy()`, autosave, `_process()` (včetně odpočtu automatického střídání období) |
| 886–1992 | Vstup a gesta (`_begin_interaction`, `_move_interaction`, `_end_interaction`) |
| 1993–3197 | Mřížka, silnice, auta, voda, lodě, mola, chodníky |
| 3198–3860 | Přenášení nákladu a přání postaviček |
| 3861–4266 | Zastávky, houkání, svátky, počasí, sezóna (včetně automatického cyklu a CLI náhledu `--season-cycle-seconds=`), audio, nastavení |
| 4267–4947 | Stavby na trati, vagony, postavičky, historie Zpět/Znovu |
| 4948–5395 | Ruční stanice, kamera, kino, běh na pozadí, nový svět |
| 5396–6381 | Mazání, kreslení a opravy tratí (deleguje na `track_*.gd`, `rail_*.gd`) |
| 6382–6459 | `_draw()`: jen overlay (mřížka, přichycení) |
| 6460–6754 | Veřejná fasáda `request_*` pro 3D a hru (`request_vehicle_drive`, `request_boat_drive`, `request_play_tap`, `request_figure_move`, `request_vehicle_speed`) |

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
