# Maintenance VI-A – Statický audit 2D/3D vykreslování

- **Rozsah:** výhradně statická analýza kódu (bez spouštění Godotu, testů ani benchmarků).
- **Ověřená revize:** `174523c` (větev `relay/jsi-pracovn-agent-v-repozit-i-vl-ky-godo`).
- **Kontext:** navazuje na O1/O2 v [work/character-art-iii.md](character-art-iii.md), profilování v [work/cpu-cost.md](cpu-cost.md) a plán v [PLAN.md](../PLAN.md). Počet volání `_draw()` z censu `BENCH_2D_DRAWS` **není důkazem CPU ceny** – skutečnou cenu všech kandidátů musí potvrdit až sonda na zařízeních (Galaxy Tab A7, Moto G73).

---

## A1 – Architektura 2D/3D vykreslování a přepínání pohledu

### 1. Vlastnictví stavu vs. kresba a smíšené uzly

| Vrstva | Uzly / moduly | Vlastnictví herního stavu | Kresba / vedlejší efekty |
|---|---|---|---|
| **Datový model** | `WorldState` (`scripts/world_state.gd`) | Vlastní seznamy entit, povrchy (`landscape_cells`, `roads`, `streams`, `walkways`), prostředí, `generation`. | Žádná kresba; poskytuje read-only DTO (`read_vehicles`, `read_payloads`, `scan_live_features`, `read_boats`, `read_switches`, `read_chimneys`, `read_locomotives`). |
| **Koordinátor** | `Main` (`scripts/main.gd`) | Composition root, vstup, gesta, ukládání, přání (`_refresh_wishes`), veřejné příkazy `request_*`. | `_draw()` jen 2D pomůcky (mřížka, přichycení) + `_snap_hints`. |
| **Čistá simulace (bez `_draw`)** | `RoadTraffic`, `CarParking`, `FigureWalks`, `ProduceTakers`, `StationHelpers`, `WaitingInvitations`, `Soundscape` | Běží v `_process()` nepřetržitě v obou pohledech (pokud není pauza). | Žádné vlastní `_draw()`; občas volají `queue_redraw()`/`refresh_visual()` na entitách. |
| **Smíšené 2D entity (NEVYPÍNAT `_process` ani `visible`!)** | `Train`, `RoadCar`, `Boat`, `Cargo`, `RailFeature` (+ `Depot`, `Garden`, `Playground`, `Station`, `BusStop`, `BusTerminal`, `ParkingLot`, `FuelStation`, `Pier`, `Lamp`, `RockCluster`, `Snowman`), `RailJunction`, `RailCrossings` | **Nesou živý herní stav a transformace čtené 3D pohledem i simulací** (`position`, `rotation`, `visible`, `barrier`, `approaching`, `swing_angle`, `carousel_angle`, `growth`, `hop_height()`, `walk_heading()`, `covers()`, `bridge_covers()`, `resident()`), zvuky (`_horn`, `_sound`, `_react_sound`) i 2D/3D hit-testy. | Zároveň mají `_draw()` (a pomocné potomky `Node2D`), které okno ve 3D ořezává. |
| **Vrstvy světa (cache + indexy + 2D kresba)** | `Landscape` (+ `TerrainChunk`), `Streams`, `Walkways`, `Roads` | Nevlastní obsah (sdílí `WorldState`), ale drží prostorové indexy, grafy a `rail_bridges` / `road_crossings` nutné pro simulaci i 3D. | 2D kresba přes `BatchCanvas` nebo `SubViewport` atlas (`Landscape._atlas`). |
| **Čistě 2D vizuální vrstvy** | `Smoke` (`scripts/smoke.gd`), `VehicleAtlas` (`scripts/vehicle_atlas.gd`), `Atmosphere` (`scripts/atmosphere.gd`), 2D editační overlaye (`HouseRotation`, `VehicleControls`, `SelectionHint`, `PlacementPreview`, `ErasePreview`, `RemoveTarget`) | Žádný sdílený herní stav čtený 3D ani simulací (`Smoke` má 3D protějšek `ChimneySmoke`). | Pouze 2D vykreslení a lokální vizuální animace/cache. |
| **3D pohled a kontroler** | `ViewMode` (`scripts/view3d/view_mode.gd`), `WorldView` (`scripts/view3d/world_view.gd`), `ModelLOD`, `Scenery`, `Infrastructure`, `ChimneySmoke`, `LampLighting`, `StaticLampLight`, `FigureMove`, `CabPicker` | Nevlastní stav světa; mění hru jen přes `Main.request_*`. Drží 3D kameru, `SubViewport`, `FrameGuard` a 3D modely. | Vzniká líně při prvním vstupu do 3D (`main.gd:3928–3933`). |

### 2. Textové schéma a mapa závislostí

```text
Root Window (Viewport) — canvas_cull_mask: 2D = ALL_LAYERS (0xFFFFF), 3D = OVERLAY_BIT (1 << 1)
└─ Main (Node2D, scripts/main.gd) [vrstva 1 — ve 3D ořezáno]
   ├─ WorldState (RefCounted)  <═══ čtou DTO ═══╗
   ├─ VehicleAtlas (Node + 1–4× SubViewport)    ║
   ├─ Landscape (z=-5, SubViewport atlas + TerrainChunk[]), Streams (-3), Walkways (-2 + 2× Node2D), Roads (-1)
   ├─ Simulátory (Node): RoadTraffic, StationHelpers, ProduceTakers, CarParking, FigureWalks, WaitingInvitations, Soundscape
   ├─ _track_layer (Node2D): Track[], RailCrossings
   ├─ _train_layer (Node2D): Train[] → { Car[], _wait_indicator (Node2D), _horn }
   ├─ _cargo_layer (Node2D): Cargo[] (postavičky/zvířátka/bedny; přemísťují se i pod Station/Car.Seat/Boat/House/Garden/Playground)
   ├─ RailFeature[] + podtřídy (crossing, bridge, tunnel, domy, depot+_roof, garden+_fx, playground, …), RailJunction[] (+_overlay)
   ├─ Smoke (Node2D, z=10) [čistě 2D pára/kouř — ve 3D ořezáno, ale _process + _draw běží]
   ├─ Weather (CanvasLayer 14→16, vis_layer 1→2): _rain, _snow (v 3D skryto), _mist (ve 3D stále přítomno) + _spatial_snow v 3D
   ├─ Atmosphere (CanvasLayer 15): EveningPaint [ve 3D visible=false + return v _draw]
   ├─ Toolbar (CanvasLayer 20) [ve 3D _mark_overlay → vis_layer |= 2, zůstává viditelný]
   └─ ViewMode (Node, process_priority=100, líně při 1. vstupu do 3D)
      ├─ _layer (CanvasLayer 15, vis_layer |= 2)
      │  └─ SubViewportContainer (visible = shown)
      │     └─ SubViewport (own_world_3d=true, UPDATE_ALWAYS / UPDATE_DISABLED)
      │        └─ WorldView (Node3D) ═══════════╝
      │           ├─ Scenery, Infrastructure, ModelLOD, GroundShadows, ChimneySmoke, WishSheet (SubViewport)
      │           ├─ LampLighting (_process!), StaticLampLight (_process!)
      │           └─ FigureMove (_process!)
      └─ _controls (CanvasLayer 17, vis_layer |= 2): CabPicker, 3D tlačítka, _notice
```

Závislostní směr: **Simulace a 2D entity → `WorldState` (DTO) → `WorldView.sync()` / `update_live()` (voláno z `ViewMode._process()` s `process_priority = 100`)**. Zpětná vazba z 3D jde výhradně přes `Main.request_*` (`main.gd:6211–6505`).

### 3. Přepnutí 2D ↔ 3D, `visible`, `process_mode` a změny za neaktivního pohledu

- **Vstup do 3D (`view_mode.gd:298–350`):**
  1. `world._cancel_interaction()` (`:315`), uloží se 2D kamera (`:316`).
  2. `view.ensure_built(world.world_state, true)` (`:317` nebo asynchronně přes `_prepare` `:305–308, 358–383`).
  3. `container.visible = true` (`:328`), `viewport.render_target_update_mode = UPDATE_ALWAYS` (`:330`).
  4. `world._weather_effects.set_spatial_view(true, _layer.layer + 1)` (`:327`) přepne `Weather` na vrstvu 16 a `visibility_layer = 2`, skryje 2D sníh (`weather.gd:27–34`).
  5. `get_viewport().canvas_cull_mask = OVERLAY_BIT` (`:334`). **Žádný 2D uzel se neskrývá (`visible` zůstává `true`) ani se mu nemění `process_mode`!** Důvod: kód simulace i interakcí čte `is_visible_in_tree()` (`cargo.gd:192,207,231,247`, `rail_feature.gd:85,256,308`, `world_state.gd:363`, `playground.gd:129`, `garden.gd:129`).
  6. **Důsledek enginu:** `canvas_cull_mask` vyřadí 2D `CanvasItem` až při rasterizaci/cullingu v `RenderingServer`, ale **nezastaví `_process()` ani vykonání GDScript `_draw()` po `queue_redraw()`** (stejné pozorování již komentuje `atmosphere.gd:21–22`).
- **Návrat do 2D (`view_mode.gd:326–342`):**
  1. `container.visible = false`, `viewport.render_target_update_mode = UPDATE_DISABLED`.
  2. `get_viewport().canvas_cull_mask = ALL_LAYERS`.
  3. `get_tree().call_group("cargo_culled_figures", "redraw_after_cull")` (`:336`) — obnova postaviček potlačených O1.
  4. Obnovení 2D kamery (`:338–341`).
  5. **Poznámka k opačnému směru (3D uzly při 2D po 1. návštěvě 3D):** `ViewMode._process` končí okamžitě (`view_mode.gd:570`), takže `WorldView.sync()`, `update_live()` ani `ModelLOD.update()` neběží. **Zůstávají ale běžet `_process()` tří potomků uvnitř `SubViewport`:** `LampLighting._process` (`scripts/view3d/lamp_lighting.gd:134`, každých 0,25 s třídí lampy a mění světla), `StaticLampLight._process` (`scripts/view3d/static_lamp_light.gd:341`, každý snímek bitový OR na `camera.cull_mask`) a `FigureMove._process` (`scripts/view3d/figure_move.gd:100`, levný `if selected == 0`).
- **Změny světa za neaktivního pohledu:**
  - *Během 2D (3D neaktivní):* editace vysílá `WorldState.edited` → `WorldView._on_edited()` nastaví `_geometry_dirty = true` (`world_view.gd:1638–1639`). Při příštím vstupu do 3D zavolá `needs_build` / `ensure_built(..., verify=true)` porovnání `signature()` bez živých hodnot a `WorldState.generation` (`world_view.gd:1644–1677`); při shodě nepřestavuje.
  - *Během 3D (2D ořezáno):* živé změny (pohyb vozidel, přání, růst zahrady, změna sezóny/večera/Vánoc z toolbaru) normálně mutují 2D uzly a většinou na nich volají `queue_redraw()`. U uzlů bez O1 se 2D příkazy přegenerují do `CanvasItem` hned (zbytečně); u `Cargo` (O1) se `_draw` přeskočí a dožene jedním `redraw_after_cull()` při návratu.

### 4. Invalidace, cache a přesný mechanismus O1 / O2

- **Existující 2D cache:**
  - `VehicleAtlas` (`scripts/vehicle_atlas.gd:18,27–97`): až 4 `SubViewport` stránky pro `car`/`bus`/`loco`/`wagon`; při cache-miss spouští `UPDATE_ONCE` a přes `RenderingServer.frame_post_draw` vyvolá `queue_redraw()` čekajících vozidel.
  - `Landscape` (`scripts/landscape.gd:63–77,373–458`): `SubViewport` sezónní atlas (`UPDATE_ONCE` při změně sezóny), `_decor_cache` (strop 8 192 buněk) a `TerrainChunk` uzly plněné přes `RenderingServer.frame_post_draw → _prepare_pending()` (1,5 ms/snímek + 2 ms `railside`).
  - `Roads._art_cache` (`scripts/roads.gd:1542–1544`): cache kresby potvrzených silnic.
  - `BatchCanvas` (`scripts/batch_canvas.gd`): slučuje kresbu jedné entity do jediného `canvas_item_add_triangle_array`, ale při každém `queue_redraw()` se celá teselace počítá znovu v GDScriptu (kromě O2).
- **O1 – potlačení 2D kresby postaviček ve 3D (`scripts/cargo.gd:13–15, 200–202, 459–482`, `scripts/view3d/view_mode.gd:334–336`):**
  - V `Cargo._draw()` pro postavičky (`not character_kind.is_empty()`): test `if skip_culled_figures and get_viewport().canvas_cull_mask & visibility_layer == 0:` přidá uzel do skupiny `"cargo_culled_figures"` a okamžitě se vrátí (vynechá `BatchCanvas`, `CharacterArt.draw_character`, i `_draw_wish`).
  - Při návratu do 2D zavolá `ViewMode.set_mode()` `get_tree().call_group("cargo_culled_figures", "redraw_after_cull")`, což uzel ze skupiny odebere a zavolá jedno `queue_redraw()`.
  - *Detail:* bedny (`character_kind.is_empty()`) O1 neřeší (překreslují se jen při změně/položení, ne při chůzi). Signál `draw` se u postaviček stále emituje, ale `_draw()` skončí v 1 podmínce.
- **O2 – trojúhelníková cache 2D vzhledů osob (`scripts/character_art.gd:8–35`, `scripts/batch_canvas.gd:45–60`):**
  - Pro `kind == "person" and look > 0 and cached_looks and canvas is BatchCanvas` se geometrie (včetně stínu) nahraje jednou bez transformace pod klíčem `[look, christmas, Color8(r8,g8,b8,a8)]` do `_look_triangles` (strop `LOOK_CACHE_LIMIT = 128`, pak `clear()`).
  - Další kresby jen zavolají `canvas.append_recorded(triangles)` (`_xf * points`), bez opakované teselace. Look 0, zvířata a UI bez `BatchCanvas` jedou přímou cestou.

### 5. Kritické 2D uzly, které nesou herní logiku (nelze vypnout)

Vypnutí `visible = false` nebo `process_mode = DISABLED` je **nepřípustné** u těchto 2D uzlů, protože na nich přímo stojí simulace, zvuk nebo 3D synchronizace:
- `RailFeature` (přejezdy: `approaching`/`barrier` čtené `RoadTraffic` i `WorldView`; mosty: `bridge_covers()` a zvuk drkotání `rail_feature.gd:120–124`; tunely: `covers()` a ozvěna; domy: `resident()` pro komíny a přání).
- `Train` (`_run_process` pohybuje soupravou, aktualizuje `cars[i].position/rotation/visible`, `car_locations()` a spouští `StationHelpers`).
- `RoadCar` (stav jízdy, `braking()`, `blinker_lit()`, `seats` – pozor: `Seat.rotation = -rotation` ovlivňuje `item.global_transform`, ze kterého `WorldState.read_payloads()` čte `pose.transform` a `WorldView._sync_payloads()` počítá `facing` na `world_view.gd:2176, 2198`).
- `Boat` (`_process` řídí plavbu, vyhýbání, přistávání, `wake_*`, `_fold`).
- `Depot` (`_process` otevírá/zavírá vrata `barrier`, vypouští čekající vlaky `_release_trains()`).
- `Garden` (`step` řídí růst záhonů `_grow` a postup zalévání `play_progress`).
- `Playground` (`step` simuluje houpačku, skluzavku, kolotoč a `pose_children()` čtené 3D).
- `Cargo` (`walk_to` tweeny mění `position`, `_process` snižuje `hop_left`/`wave_left`/`react_time`/`reaction`, čte se `hop_height()` a `walk_heading()`, spouští zvuky).
- `RailJunction` (`ports`, `selected`, `shown`, `blocked`, kliknutí).
- `Roads`, `Streams`, `Walkways`, `Landscape` (vlastní prostorové indexy, `near_rail`/`near_water`, lávky).

**Bezpečný vzor pro případnou optimalizaci je proto výhradně princip O1 (přeskočit 2D kresbu v `_draw()` nebo odložit `queue_redraw()` při `canvas_cull_mask & visibility_layer == 0` a obnovit při návratu do 2D)** — nikoli vypínání simulačních uzlů. Výjimkou může být pouze čistě 2D dekorační uzel bez čtenářů (`Smoke`).

---

## A2 – Audit 2D práce během 3D po kategoriích

Rozlišení v každé kategorii: **(1)** nezbytná simulace, **(2)** nezbytná aktualizace sdíleného stavu, **(3)** nezbytný zvuk a interakce, **(4)** práce jen pro 2D kresbu, **(5)** účel nejasný.

### 1. Koleje a jejich vizuální prvky (`track.gd`, `rail_crossings.gd`, `rail_feature.gd` – mosty, tunely, legacy `animal`)
- **(1)(2):** `Track` vlastní `curve` a `closed` (nemá `_process`). `RailFeature` (most, tunel) počítá `covers()`, `bridge_covers()`; u mostu `_process` (`rail_feature.gd:84–128`) kontroluje obsazení vlaky.
- **(3):** Most přehrává zvuk drkotání vlaku (`rail_feature.gd:120–124`); tunel ozvěnu houkačky (`:312–318`).
- **(4) 2D kresba ve 3D:**
  - `Track._draw` (`track.gd:191`): pouze po editaci (`add_point`/`use_curve`), ve 3D za jízdy **0×**.
  - `RailCrossings._process` (`rail_crossings.gd:17–31`): **každý snímek** v 2D i 3D alokuje `PackedStringArray` a skládá podpis všech tratí a výhybek (`_current_signature()`), ačkoliv se ve 3D tratě needitují; `queue_redraw()` (`:45`) jen při změně podpisu.
  - `RailFeature` tunel: `queue_redraw()` jen při `was_reacting` po zahoukání (`rail_feature.gd:100`, 0,7 s).
  - `RailFeature` most: `queue_redraw()` ve `_process` nevolá (`elif kind != "bridge"` na `:128`); přesto v každém snímku prochází `world._trains` a `car_locations()` (potřebné pro zvuk `:120–124`).
  - `RailFeature` legacy `kind == "animal"` (pokud je ve starém světě): `rail_feature.gd:128` spadne do `elif kind != "bridge": refresh()` → **každý snímek** `queue_redraw()` i ve 3D (ořezáno enginem).
- **(5):** Žádný nejasný účel.

### 2. Přejezdy a výhybky (`rail_feature.gd` `kind == "crossing"`, `rail_junction.gd`)
- **(1)(2):** Přejezd v `rail_feature.gd:102–119` počítá `approaching` (obsazení + `distance_ahead_to(..., 200.0)`) a pohybuje `barrier` (`0..1`), což čtou `RoadTraffic` i `WorldView` (`scan_live_features`). Výhybka v `rail_junction.gd:60–67` animuje `shown` a snižuje `blocked`.
- **(3):** Výhybka `_click.play()` při přepnutí (`rail_junction.gd:52`).
- **(4) 2D kresba ve 3D (HLAVNÍ NÁLEZ CENSU):**
  - Přejezd (`rail_feature.gd:126–127`): **každý snímek**, dokud `approaching or was_approaching or barrier != was_barrier`, volá `queue_redraw()`. Ve `_draw()` (`:398, 419–429`) tvoří `BatchCanvas` a kreslí pruhovaná břevna + blikající světla (`_draw_barriers`, `:245–252`) — ve 3D plně ořezáno enginem.
  - Výhybka (`rail_junction.gd:67`): volá `queue_redraw()` jen během animace přepnutí (`shown` ~0,2 s) nebo `blocked`; skrze `draw.connect(_overlay.queue_redraw)` (`:38`) překreslí i neskriptované `_overlay` (`_draw_route`, těžká geometrie kolejnic/pražců/srdcovky přes `BatchCanvas`). Během běžného 3D provozu bez přepínání 0×.
- **(5):** Žádný nejasný účel.

### 3. Vlaky a vagony (`train.gd`, `Train.Car`, `train._wait_indicator`)
- **(1)(2):** `Train._process` (`train.gd:364–432`) posouvá vlaky, kontroluje přejezdy, depa, stanice, umisťuje `cars[i]` (`_place_cars`), nastavuje `cars[i].visible` v depu.
- **(3):** Houkačka `_horn.play()` (`train.gd:132`).
- **(4) 2D kresba ve 3D (HLAVNÍ NÁLEZ `Node2D` BEZ SKRIPTU):**
  - `_wait_indicator` (`Node2D.new()`, `train.gd:56, 103`): kdykoli vlak čeká ve stanici s automatickým odjezdem nebo `auto_drive` na konci trati (`_departure_remaining >= 0.0`), `train.gd:378` volá **`_wait_indicator.queue_redraw()` každý snímek** (10 s = ~600 překreslení na jednu zastávku!). `_draw_wait_indicator()` (`:660–688`) skládá 50vrcholový výsečový polygon (`pie`) a kružnici s 48 segmenty — čistě 2D UI bublina, ve 3D ořezaná enginem.
  - `Train.Car` (vnitřní třída, `train.gd:692–737`): `cars[0].queue_redraw()` při zastavení/rozjezdu/čekání (`:150, 172, 186, 516, 527, 537`); prázdný vagon při `wave()` (pozvánka z `WaitingInvitations`) běží `_process` 1,8 s a volá `queue_redraw()` každý snímek (`:715–718`). Ořezáno enginem.
  - `Train._run_process` (`:427–431`): při `SmokeVariants == "baseline"` emituje `puff` do 2D `Smoke` (v produkci je `SmokeVariants.current == "B"`, takže větev neběží, kromě `honk()` `:138`).
- **(5):** Žádný nejasný účel.

### 4. Auta a autobusy (`road_car.gd`, `road_traffic.gd`, `car_parking.gd`, `vehicle_atlas.gd`)
- **(1)(2):** `RoadTraffic._process` (`road_traffic.gd:182`) a `CarParking._process` (`car_parking.gd:34`) řídí celý silniční provoz a parkování; `RoadCar.pose()` (`road_car.gd:184–203`) aktualizuje `position`, `rotation` a `seats` (čte `WorldState.read_vehicles/read_payloads`).
- **(3):** Klakson `_horn.play()` (`road_car.gd:131`).
- **(4) 2D kresba ve 3D:**
  - `RoadCar.refresh_visual()` (`road_car.gd:258–262`), voláno z `road_traffic.gd:304, 437` každý krok provozu: porovnává 10prvkové nově alokované pole `state` a při každé změně (`waiting`, `junction_held`, `blinker_lit()` ~2,5×/s u čekajících odbočujících aut, nebo **každý snímek** při `dwell_remaining > 0` u autobusu na zastávce!) volá `queue_redraw()`. Ve `_draw()` (`:265–287`) volá `VehicleAtlas.paint()` + blinkr/kužely/odpočet zastávky; ve 3D ořezáno enginem.
  - `VehicleAtlas` (`vehicle_atlas.gd:18, 47–48, 75–84`): při každém snímku běží `frame_post_draw → _finish_pages()`; pokud auto ve 3D poprvé přejde do nové kombinace `[kind, color, braking, lights]`, `paint()` z `RoadCar._draw()` spustí 2D `SubViewport` rasterizaci (`UPDATE_ONCE`) a po snímku znovu `queue_redraw()` auta — zbytečná 2D GPU+CPU práce ve 3D.
  - `RoadCar._process` (`road_car.gd:99–100`): běží každý snímek na všech 32 autech (`for seat in seats: seat.rotation = -rotation`), ačkoli `pose()` (`:202`) i `CarParking._move()` (`car_parking.gd:115`) tutéž rotaci už nastavují.
- **(5) Účel nejasný:** zda `RoadCar._process` ještě potřebuje nějaká cesta mimo `pose()`/`CarParking._move()` (např. tažení/otočení vozidla rukou ve 2D nebo obnova z historie) — před případným odstraněním nutno ověřit.

### 5. Kouř a pára (`smoke.gd`, `smoke_variants.gd` vs. 3D `chimney_smoke.gd`)
- **(1)(2)(3):** **Žádný** — `world._smoke` (`scripts/smoke.gd`) nemá žádné čtenáře v simulaci ani ve 3D, neukládá se, nevydává zvuk a nemá interakci. 3D kouř žije zcela samostatně v `WorldView.update_live()` → `ChimneySmoke` (`world_view.gd:408–420`, čte `source.read_chimneys()` a `source.read_locomotives()`).
- **(4) 2D kresba + 2D simulace běžící ve 3D (DRUHÝ HLAVNÍ NÁLEZ CENSU):**
  - Protože `SmokeVariants.current == "B"` (`smoke_variants.gd:41`), běží `smoke.gd:_process()` (`smoke.gd:81–102`) **každý snímek celoročně**:
    - `_locomotives(delta)` (`:136–156`) pro každou z 5 lokomotiv volá `_covered(at)` (`:60–64`), což projde všechna `world._features` a u každého tunelu zavolá `feature.covers(at)` → `spine()` + `_spine_distance()` (vzorkování `Curve2D`!), **každý snímek pro každou lokomotivu** — duplicitně k `WorldState.read_locomotives()` (`world_state.gd:485–499`)!
    - `_chimneys(delta)` (`:107–130`) ve Vánocích projde všechny domky a volá `feature.resident()` (duplicitně k `read_chimneys()`).
    - `_advance_clouds(delta)` (`:181–192`) projde až 144 slotů poolu.
    - `queue_redraw()` (`:95` nebo `:101`) se zavolá **každý snímek** → `_draw()` / `_draw_clouds()` (`:199–236`) počítá `sin`, rotace, protažení a `draw_texture_rect_region` pro každý obláček — vše ve 3D ořezáno enginem.
- **(5):** Žádný nejasný účel. (Pozor na testy `smoke_variants_checks.gd`, které volají `world._smoke._process(0.1)` přímo — případný guard by musel respektovat testy a při návratu do 2D čistě navázat nebo vyčistit staré obláčky.)

### 6. Postavičky a zvířátka (`cargo.gd`, `figure_walks.gd`, `produce_takers.gd`, `station_helpers.gd`, `waiting_invitations.gd`, `main._refresh_wishes`)
- **(1)(2):** `FigureWalks`, `ProduceTakers`, `StationHelpers`, `WaitingInvitations` (vše `Node`, bez `_draw`), `Main._refresh_wishes` (každých 0,4 s, `main.gd:814–816, 3218–3275`), `Cargo.walk_to` tweeny a `Cargo._process` (`hop_left`, `wave_left`, `react_time`, `reaction`).
- **(3):** Zvuky v `Cargo.react()` (`_react_sound`) a `Cargo.react_to_horn()` (`_rabbit_sound`).
- **(4) 2D kresba ve 3D:**
  - **O1 + O2 už v produkci:** `Cargo._draw()` (`cargo.gd:463–465`) pro všechny postavičky i zvířátka ve 3D okamžitě končí (0 volání `CharacterArt.draw_character`, 0 `_draw_wish`); při návratu do 2D se jednou překreslí (`view_mode.gd:336`).
  - Zůstává drobná režie `queue_redraw()` volaného při chůzi (`_walk_at` `:350`), mávání (`:218`), reakci (`:222,225`) a shlukování přání (`wish_compact`/`wish_hidden`/`wish_side` settery `:102,109,116`), což spustí prázdné `_draw()` s 1 `if` + `add_to_group` (a emituje signál `draw`).
  - `Cargo._process` zůstává trvale zapnutý pro `character_kind == "rabbit"` (`cargo.gd:35, 120, 227`), i když králíček právě nereaguje (pouze 4 porovnání floatů).
  - `Main._refresh_wishes` (`main.gd:3244–3275`) počítá každých 0,4 s shlukování 2D/3D bublin (`_refresh_wish_crowding`, $O(N^2)$ přes postavičky s přáním; `wish_spec()` čte i 3D pro sdružené bubliny, takže je sdílené).
- **(5):** `WaitingInvitations._waiting_figure` (`waiting_invitations.gd:31`) filtruje postavičky podle `world._visible_world_rect()` (2D kamery!) i během 3D pohledu — vedlejší efekt, ne výkonový problém (běží jednou za 0,5 s po 14 s ticha).

### 7. Voda, vlnky a lodě (`streams.gd`, `boat.gd`, `pier.gd`, `stream_traffic.gd`)
- **(1)(2):** `Boat._process` (`boat.gd:231–248`) řídí plavbu, vyhýbání, nástup/výstup, `_fold` stěžně a `_wake_tick()` (čteno 3D přes `WorldState.read_boats()`). `Streams` a `Pier` drží vodní index a geometrii mol (bez `_process`).
- **(3):** Žádný stálý zvuk v `_draw`; 3D čte stav loďky a cestujících.
- **(4) 2D kresba ve 3D:**
  - `Streams._draw` (`streams.gd:617`) a `Pier._draw` (`pier.gd:215`): jen při editaci/změně sezóny (0× za běhu).
  - `Boat._draw` (`boat.gd:2058–2062`): při běžné plavbě po jezeře/potoku se nepřekresluje každý snímek (pohybuje se jen transformací uzlu), **ale** během `_pier_step` (`boat.gd:840, 857`) a otáčení na místě v potoce (`boat.gd:1584`) volá `queue_redraw()` **každý snímek** (a dále při změně režimu/čekání/trasy `:194,204,298,326,939,981,1059,1095,1141,1527,1542,1592,1796,1807`). Ve `_draw()` kreslí celý trup (`BoatArt.draw_hull`) + ikonu režimu — ve 3D ořezáno enginem.
- **(5):** Proč `_pier_step` (`boat.gd:840, 857`) a `_turn_in_place` (`:1584`) volají `queue_redraw()` každý snímek, když se `draw_hull` a `mode_icon` při pouhém otočení/posunu transformace nemění (kromě případného přepnutí stínu/orientace ikony v `BoatArt.draw_mode` proti `-rotation`).

### 8. Vegetace a krajina (`landscape.gd`, `landscape_art.gd`, `TerrainChunk`, `rock_cluster.gd`)
- **(1)(2):** `Landscape` drží prostorový index překážek (`near_rail`, `_areas`), `RockCluster` drží `visible_stones()` čtené 3D při přestavbě (`world_state.gd:423`).
- **(3):** Žádný.
- **(4) 2D kresba ve 3D:**
  - `Landscape._draw` (`landscape.gd:373`) a `TerrainChunk._draw` (`:508`): jen při posunu 2D kamery (`main.gd:484` `draw.connect(_landscape.queue_redraw)`), změně sezóny nebo editaci — při stálém 3D provozu **0×**.
  - **Skrytá 2D práce po editaci/načtení:** `RenderingServer.frame_post_draw.connect(_prepare_pending)` (`landscape.gd:77, 431–457`) kontroluje jen `is_visible_in_tree()` (které je ve 3D stále `true`!). Pokud zbývají nepřipravené 2D dekorace (`_pending`) nebo běží `_railside_builder` (např. bezprostředně po načtení/resetu před vstupem do 3D), spotřebuje ve 3D až 1,5 + 2,0 ms/snímek na 2D cache a `TerrainChunk.queue_redraw()`, dokud se fronta nevyprázdní.
  - `RockCluster._world_edited` (`rock_cluster.gd:15`): při každém `WorldState.edited` volá `queue_redraw()` (ve 3D jen při editaci/vstupu postavičky do domu `rail_feature.gd:179`).
- **(5):** Žádný nejasný účel.

### 9. Budovy a animované prvky (`station.gd`, `depot.gd`, `garden.gd`, `playground.gd`, `bus_stop.gd`, `bus_terminal.gd`, `parking_lot.gd`, `fuel_station.gd`, domy, `snowman.gd`)
- **(1)(2):**
  - Statické stavby (`Station`, `BusStop`, `BusTerminal`, `ParkingLot`, `FuelStation`, domy v `RailFeature`, `Snowman`) mají `set_process(false)` (nebo žádný `_process`), překreslují se jen na změnu sezóny/večera/Vánoc/vlajky/reakce pumpy (`fuel_station.gd:173` jen po ťuknutí ve 2D).
  - `Depot._process` (`depot.gd:49–64`): posouvá vrata `barrier` a uvolňuje vlaky; každých 0,25 s kontroluje `_in_doorway()` jen kvůli 2D průhlednosti střechy `_roof.modulate.a`!
  - `Garden._process` (`garden.gd:70, 128–150`): pěstuje záhony (`_grow`) a posouvá zalévající postavičku (`play_progress`).
  - `Playground._process` (`playground.gd:39, 122, 126–173`): spí, dokud není aktivní houpačka/skluzavka/kolotoč; při aktivitě simuluje fyziku a polohu dětí.
- **(3):** 3D čte `barrier` depa, `growth` zahrady, `swing_angle`/`carousel_angle` hřiště a `payload_pose` dětí.
- **(4) 2D kresba ve 3D:**
  - `Depot`: během otevírání/zavírání vrat volá `_roof.queue_redraw()` každý snímek (`depot.gd:53`); každých 0,25 s volá `_in_doorway()` (prochází vlaky a `car_locations()`) jen pro 2D `_roof.modulate.a` (`:57–63`), ve 3D se `_translucent` nikam nepředává.
  - `Garden`: když postavička zalévá záhon, `step()` volá každý snímek `refresh()` (`garden.gd:150`) → `queue_redraw()` celé zahrady (překreslí `GardenArt.draw` přes `BatchCanvas`!) **i** `_fx.queue_redraw()` (konev a kapky) — ve 3D plně ořezáno; při změně fáze růstu jen jednou (`:88`).
  - `Playground`: když se houpe houpačka, točí kolotoč nebo jede dítě po skluzavce, `step()` volá každý snímek `refresh()` (`playground.gd:172`) → `queue_redraw()` celého hřiště přes `BatchCanvas` (`PlaygroundArt.draw`) — ve 3D plně ořezáno.
- **(5):** Žádný nejasný účel.

### 10. Světla a sezónní efekty (`lamp.gd`, `atmosphere.gd`, `weather.gd`, vánoční prvky, 3D světla)
- **(1)(2)(3):** `Weather._process` (`weather.gd:68–90`) spravuje přechod vah `weights` a `clock` pro oba pohledy + 2D déšť (ve 3D déšť zůstává jako 2D screen-space `MultiMeshInstance2D` na vrstvě 16, `visibility_layer = 2`!).
- **(4) 2D kresba ve 3D:**
  - `Lamp`: `set_process(false)` (`lamp.gd:21`), překreslí se jen při změně sezóny/večera.
  - `Atmosphere` (`atmosphere.gd:20–32`): **již vyřešeno** — ve 3D nastaví `visible = false`, nevolá `_paint.queue_redraw()`, a v `_draw()` má `if world.in_3d(): return`.
  - `Weather._mist` (`weather.gd:78–81, 138–163`): při počasí `snow` nebo `fog` ve 3D má `_mist` `visibility_layer = 2` (není ořezáno!) a `_process` volá `_mist.queue_redraw()` **každý snímek**, přestože v mlze nastaví `_mist.weights.z = 0` a `Mist._draw()` hned skončí bez nakreslení čehokoli (`if weights.z <= 0: return`). Při `clear` spí (`set_process(false)`).
  - **Opačný směr (3D světla v 2D):** po první návštěvě 3D zůstává v `SubViewport` aktivní `LampLighting._process` (`scripts/view3d/lamp_lighting.gd:134–170`, každých 0,25 s prochází a třídí všechny lampy, každý snímek smyčka přes sloty) a `StaticLampLight._process` (`scripts/view3d/static_lamp_light.gd:341–342`, každý snímek nastavuje `camera.cull_mask`).
- **(5):** Žádný nejasný účel.

### 11. Neskriptované `Node2D` — kompletní inventář všech `Node2D.new()` v `scripts/`

| Vlastník a řádek | Proměnná | Účel (proč existuje) | Kdo volá `queue_redraw` a jak často ve 3D |
|---|---|---|---|
| `scripts/train.gd:56,103` | `_wait_indicator` | 2D bublina odpočtu / „Zzz“ nad čekající lokomotivou (`z=100`). | **Každý snímek** (`train.gd:378`), když vlak čeká na automatický odjezd (10 s) → **hlavní zdroj 400–630 v censu!** |
| `scripts/depot.gd:41` | `_roof` | 2D střecha a vrata depa nad vlaky (`z=11`). | Každý snímek během pohybu vrat (`depot.gd:53`); v klidu 0×. |
| `scripts/garden.gd:20` | `_fx` | 2D konev a kapky nad zalévající postavičkou (`z=5`). | Každý snímek během zalévání (`garden.gd:67` z `step`); v klidu 0×. |
| `scripts/rail_feature.gd:66,71,77` | `_floor` | 2D podklad pod vlakem (stín tunelu, legacy řeka mostu, ruční silnice přejezdu). | Jen v `refresh()` (`rail_feature.gd:133`): při editaci/změně sezóny (u `animal` každý snímek, ale `animal` nemá `_floor`). |
| `scripts/rail_junction.gd:32` | `_overlay` | 2D kolejnice a pražce výhybky pod vlaky (`z=-10`). | Přes `draw.connect(_overlay.queue_redraw)` (`:38`) jen při přepnutí/editaci výhybky. |
| `scripts/walkways.gd:95,99` | `_overlay`, `_crossing_overlay` | 2D kotvy při kreslení chodníků (`z=60`) a zebry/lávky (`z=0`). | Jen při editaci chodníků / změně nástroje (`walkways.gd:137,264,379,403–404`). |
| `scripts/main.gd:493` | `_snap_hints` | 2D pulzující koncové body při tažení koleje (`z=12`). | Jen při `_drawing != null` (`main.gd:851–853`); ve 3D 0×. |
| `scripts/main.gd:485,514,516` | `_track_layer`, `_train_layer`, `_cargo_layer` | Pouze kontejnery pro pořadí vykreslování (`z_index`). | Nemají `_draw` ani `draw` handler (0×). |

### 12. Další (`main.gd`, `roads.gd`, `walkways.gd`, editační UI overlaye)
- `Main._process` (`main.gd:806–862`): běží každý snímek v obou režimech; v ustáleném 3D bez editace provádí smyčku `play_time` přes `_cargo` (`:810–812`), každých 0,4 s `_refresh_wishes()` (`:814–816`), volání `_toolbar.set_cab_available(...)` (`:835`) a kontrolu `_roads.ends_shown`/`signs_shown` (`:843–850`). Žádné `queue_redraw()` v klidu.
- `Roads._draw` (`roads.gd:1555`), `Walkways._draw` (`walkways.gd:946`): pouze po editaci / změně sezóny (0× za běhu).
- Editační overlaye (`HouseRotation`, `VehicleControls`, `SelectionHint`, `PlacementPreview`): mají `set_process(false)` mimo aktivní výběr/náhled; `ErasePreview` nemá `_process`.
- `RemoveTarget._process` (`remove_target.gd:19–23`, `Control` uvnitř `Toolbar`): běží každý snímek, ale když `visible == false` (neaktivní přenášení), jen dvě volání `move_toward` bez `queue_redraw()`.

---

## Vysvětlení výsledků censu `BENCH_2D_DRAWS` (stress dav, 3D, 8 s)

Census (`experiments/view3d/comparison.gd:1744–1758`) připojuje signál `draw` všech `Node2D` pod `world` a sčítá je podle `script.resource_path.get_file()` (nebo `Node2D` bez skriptu; vnitřní třídy GDScriptu mají prázdný `resource_path` → „vestavěné skripty“). V 8 s na PC (~60–90 FPS, tj. ~480–720 snímků) ve světě `stress` (`experiments/view3d/fixtures.gd`, `gameplay_fixture.gd`: 5 vlaků, 4 automatické stanice, 12 přejezdů, 32 aut/autobusů):

1. **`rail_feature.gd` (1 300–2 200):** 12 automatických železničních přejezdů (`roads.gd:1516`) a 5 jedoucích vlaků → v průměru ~2,5–3,5 přejezdu je v každém snímku ve stavu `approaching` nebo hýbe závorou a volá `queue_redraw()` (`rail_feature.gd:127`). `2,5–3,5 × 480–720 ≈ 1 200–2 500`. Domy, zastávky, parkoviště, mosty ani tunely k tomu v `stress` nepřispívají.
2. **`smoke.gd` (460–730):** jediný uzel `world._smoke`, ale protože v produkci běží `SmokeVariants.current == "B"` celoročně pro lokomotivy (`smoke.gd:91, 95, 136–156`), je `_live_clouds > 0` na každém snímku → přesně 1 `queue_redraw()` na snímek (`480–720`).
3. **`Node2D` bez skriptu (400–630):** `Train._wait_indicator` (`train.gd:56, 378`). Všechny 4 stanice v `stress` mají `automatic_departure = true` (`fixtures.gd:56`), takže kdykoli vlak čeká 10 s na odjezd, `_wait_indicator.queue_redraw()` běží každý snímek (~0,8–1,0 čekajícího vlaku v průměru = `400–630`).
4. **`road_car.gd` (130–150):** 32 vozidel volá `refresh_visual()` (`road_car.gd:258–262`); překreslení vzniká při přepnutí `waiting`/`junction_held`, při blikání blinkru čekajících odbočujících aut (~2,5×/s) a každý snímek po dobu `dwell_remaining > 0` autobusu na zastávce.
5. **Vestavěné skripty `""` (~15):** hlavně `Train.Car` (`train.gd:692`) při zastavení/rozjezdu lokomotivy u stanic (`cars[0].queue_redraw()`) a ojedinělé doplnění `VehicleAtlas.Sheet` nebo `Train.Car.wave()`.

**Klíčové upozornění:** vysoký počet překreslení sám o sobě neznamená vysokou CPU cenu (např. jedno `_draw()` přejezdu kreslí ~14 primitiv přes `BatchCanvas`, zatímco jedno `_draw()` postavičky před O2 kreslilo stovky vrcholů; u `smoke.gd` může stát víc `_covered()` v `_process()` než samotné `_draw()`).

---

## Tabulka kandidátů k ověření měřením

| Subsystém | Režim | Proč práce vzniká | Důkaz `soubor:řádek` | Předpokládaná odstranitelná část *(vše HYPOTÉZA)* | Riziko regrese | Návrh levného měření (sonda `CpuProbe`) |
|---|---|---|---|---|---|---|
| **Přejezdy (`RailFeature`)** | 3D | `approaching`/`barrier` volá `queue_redraw()` každý snímek; `BatchCanvas` teseluje závory a světla i při ořezu. | `scripts/rail_feature.gd:126–127, 245–252, 398, 419–429` | **HYPOTÉZA:** přeskočit `_draw()` přejezdu (vč. legacy `animal`) při ořezu `canvas_cull_mask` (vzor O1) + jednorázové překreslení při návratu do 2D. | Nízké (pokud `_process` a `approaching`/`barrier` zůstanou beze změny; nutno ověřit návrat 3D→2D se sklopenou/zvednutou závorou). | `Probe.begin("rail_feature.draw")` kolem `RailFeature._draw()` + čítač `Probe.count("rf.crossing_draws")`; odděleně `Probe.begin("rail_feature.process")` pro cenu simulace. |
| **2D kouř a pára (`Smoke`)** | 3D | 2D `Smoke._process` + `_draw` běží každý snímek celoročně (varianta B), navíc `_covered()` prochází tunely a vzorkuje `spine()` pro každou lokomotivu, ačkoli 3D má vlastní `ChimneySmoke`. | `scripts/smoke.gd:60–64, 81–102, 136–156, 199–236`; `scripts/view3d/world_view.gd:408–420` | **HYPOTÉZA:** ve 3D přeskočit `_process` i `_draw` v `smoke.gd` (a zahodit příchozí `add_puff` nebo vyčistit při přepnutí) s čistým startem při návratu do 2D. | Nízké až střední: při návratu do 2D začne kouř z prázdna; ohlídat testy (`smoke_variants_checks.gd`, `advanced_play_test.gd`), které testují `_smoke` bez aktivního 3D. | `Probe.begin("smoke.process")` (včetně vnořeného `smoke.covered`) a `Probe.begin("smoke.draw")` + čítače `smoke.draws`, `smoke.covered_calls`. |
| **Odpočet stanice (`Train._wait_indicator`)** | 3D | Čekající vlak na automatické stanici volá `_wait_indicator.queue_redraw()` každý snímek a kreslí 50bodový koláčový polygon. | `scripts/train.gd:56, 103, 376–378, 660–688` | **HYPOTÉZA:** přeskočit `_draw_wait_indicator` (nebo `queue_redraw`) při ořezu `canvas_cull_mask` (vzor O1) + obnova při návratu do 2D. | Velmi nízké (čistě 2D indikátor; 3D ho nečte). Nutno ověřit zobrazení bubliny po návratu do 2D během čekání vlaku. | `Probe.begin("train.wait_draw")` uvnitř `_draw_wait_indicator()` + `Probe.count("train.wait_draws")`. |
| **Silniční vozidla (`RoadCar` + `VehicleAtlas`)** | 3D | `refresh_visual()` alokuje 10prvkové pole v každém kroku pro 32 aut a při blinkru / `dwell_remaining` volá `queue_redraw()`; `VehicleAtlas` může ve 3D spouštět 2D `SubViewport` (`UPDATE_ONCE`). `RoadCar._process` duplicitně zapisuje `seat.rotation` 32×/snímek. | `scripts/road_car.gd:99–100, 258–287`; `scripts/road_traffic.gd:304, 437`; `scripts/vehicle_atlas.gd:18, 47–48, 75–84` | **HYPOTÉZA:** (a) vzor O1 v `RoadCar._draw()` (zabrání i 2D `VehicleAtlas` rasterizaci ve 3D), (b) bezalokační test v `refresh_visual()` nebo odklad při 3D, (c) prověřit odstranění `RoadCar._process` (duplicitní s `pose()`/`CarParking._move()`). | Střední u (c) — `Seat.rotation` čte 3D přes `item.global_transform` (`world_view.gd:2176,2198`), musí zůstat konzistentní při tažení/restore; u (a) nízké (návrat 3D→2D se správným blinkrem/brzdou/večerem). | `Probe.begin("road_car.refresh_visual")`, `Probe.begin("road_car.draw")`, `Probe.begin("road_car.process")`, `Probe.begin("vehicle_atlas.finish")` + čítače `car.draws`, `car.atlas_updates`. |
| **Zahrada a hřiště (`Garden`, `Playground`)** | 3D | Při zalévání (`Garden`) nebo pohybu houpačky/kolotoče/skluzavky (`Playground`) volá `step()` každý snímek `refresh()` → plné `BatchCanvas` překreslení celé parcely (+ `_fx` u zahrady). | `scripts/garden.gd:63–67, 128–150, 163–188`; `scripts/playground.gd:115–123, 128–173, 278–293` | **HYPOTÉZA:** v `step()` oddělit `pose_children()`/`set_process()` od `queue_redraw()` a 2D kresbu (`_draw`, `_draw_fx`) při ořezu přeskočit (vzor O1) s obnovou při návratu. | Nízké, pokud `pose_children()` a `sync_lamps()` běží dál (3D čte `payload_pose` a `swing_angle`/`carousel_angle`/`growth`). | `Probe.begin("garden.draw")`, `Probe.begin("garden.fx_draw")`, `Probe.begin("playground.draw")` + čítače překreslení (ve scénách se zahradou/hřištěm). |
| **Depo (`Depot._roof` a `_in_doorway`)** | 3D | Pohyb vrat volá `_roof.queue_redraw()` každý snímek; každých 0,25 s běží `_in_doorway()` jen pro 2D průhlednost `_roof.modulate.a`. | `scripts/depot.gd:49–64, 82–89, 238–266` | **HYPOTÉZA:** O1 v `_draw_roof()` + přeskočit periodický `_in_doorway()` při 3D (používá se jen pro 2D `modulate.a`, kromě ručního `toggle_door()`). | Velmi nízké (při návratu do 2D jednou přepočítat `_translucent` a `_roof.queue_redraw()`). | `Probe.begin("depot.process")`, `Probe.begin("depot.roof_draw")` + čítač `depot.roof_draws`. |
| **Křížení kolejí (`RailCrossings._process`)** | 3D (i 2D) | Každý snímek alokuje a skládá textový podpis všech tratí a výhybek (`_current_signature()`), přestože ke změnám dochází jen při editaci. | `scripts/rail_crossings.gd:17–32` | **HYPOTÉZA:** nahradit per-frame polling reaktivní invalidací z `WorldState.edited` / `RailNetwork.refresh()` (nebo ve 3D při nezměněné revizi přeskočit). | Střední (nutno pokrýt všechny cesty měnící koleje/výhybky/viditelnost včetně Zpět/Znovu a náhledů). | `Probe.begin("rail_crossings.process")` (změřit cenu `stress` vs. velký svět s mnoha tratěmi). |
| **Počasí mlha/sníh (`Weather._mist`)** | 3D (mlha/sníh) | `_mist.queue_redraw()` běží každý snímek i ve 3D mlze/sněhu (`visibility_layer = 2`), ačkoliv v 3D mlze `_mist.weights.z = 0` a `_draw()` nic nekreslí. | `scripts/weather.gd:75–81, 155–163` | **HYPOTÉZA:** volat `_mist.queue_redraw()` jen když `_mist.weights.x > 0` nebo `_mist.weights.z > 0` (nebo jednorázově při vyčištění na 0). | Velmi nízké (ověřit přechod déšť/mlha ↔ jasno v obou pohledech). | `Probe.count("weather.mist_draws")` a `Probe.begin("weather.process")` v profilu `driver_fog` a se sněhem. |
| **Příprava 2D dekorací (`Landscape._prepare_pending`)** | 3D (po načtení/editaci) | `RenderingServer.frame_post_draw` kontroluje `is_visible_in_tree()` (ve 3D stále `true`) a může ve 3D dokončovat 2D `TerrainChunk`/`railside` cache. | `scripts/landscape.gd:77, 431–457` | **HYPOTÉZA:** při ořezání 2D (`canvas_cull_mask & visibility_layer == 0`) pozastavit `_prepare_pending` do návratu na 2D mapu. | Nízké (ověřit, že žádný 3D čtenář ani test nečeká na `preparation_pending()` během 3D; `railside` ve 3D používá vlastní 3D stavbu). | `Probe.begin("landscape.prepare_pending")` + `Probe.count("landscape.prepared_in_3d")`. |
| **Loďky (`Boat._draw`)** | 3D (scény s loďkami) | `_pier_step` a otáčení v potoce volají `queue_redraw()` každý snímek. | `scripts/boat.gd:840, 857, 1584, 2058–2062` | **HYPOTÉZA:** O1 v `Boat._draw()` (přeskočit kresbu při ořezu + obnova při návratu do 2D). | Velmi nízké (3D čte `read_boats()`, ne 2D kresbu). | `Probe.begin("boat.draw")` + `Probe.count("boat.draws")` ve scéně `gameplay_boat_streams`. |
| **3D lampy při 2D (`LampLighting`, `StaticLampLight`)** | **2D** (po 1. návštěvě 3D) | Po návratu do 2D běží v `SubViewport` dál `_process()` pro výběr 3D lamp a bitovou masku 3D kamery. | `scripts/view3d/lamp_lighting.gd:134–170`; `scripts/view3d/static_lamp_light.gd:341–342`; `scripts/view3d/figure_move.gd:100–102` | **HYPOTÉZA:** při `mode == MAP` vypnout zpracování podstromu `WorldView` (`view.process_mode = PROCESS_MODE_DISABLED` nebo `set_process(false)` na těchto 3 uzlech) a při návratu do 3D zapnout. | Nízké (ověřit, že 3D tweeny nebo přestavba při vstupu do 3D nečekají na `_process` před aktivací `set_mode`). | `Probe.begin("view3d.lamp_lighting_process")` + čítač volání během 2D mapy po cyklu 2D→3D→2D. |

### Doporučené pořadí měření (bez zásahu do produkce)

1. Přidat lehkou diagnostickou sondu `CpuProbe` (vypnutou mimo benchmark) na top 4 kandidáty z censu (`rail_feature.draw`, `smoke.process` + `smoke.draw`, `train.wait_draw`, `road_car.draw` + `road_car.refresh_visual`) a na `rail_crossings.process` + `landscape.prepare_pending`.
2. Změřit v `stress` (`gameplay` + `crowd`) na **Galaxy Tab A7** a **Moto G73** podíl těchto položek na nezměřeném zbytku `main_update` (~5 ms z [work/cpu-cost.md](cpu-cost.md)) a porovnat i 2D mapu po 2D→3D→2D (`view3d.lamp_lighting_process`).
3. Teprve pro položky s prokázanou cenou implementovat oddělení (vzor O1) po jedné, s A/B ověřením P95 na zařízeních a regresními testy návratu 3D→2D.

---

## Otevřené otázky a neověřené body

- **Skutečná CPU cena na zařízeních:** žádný z kandidátů v tabulce nebyl měřen časovačem (statická analýza); reálný přínos na A7 (Adreno 610 / CPU limit `stress` > 40 ms) a Moto G73 může být od neměřitelného po několik ms.
- **Scéna s hřištěm/zahradou/loďkami/Vánocemi:** původní census `BENCH_2D_DRAWS` běžel na `stress crowd` za jasného dne (bez zahrady, hřiště, loděk, mlhy a Vánoc), takže `Garden`, `Playground`, `Boat`, `Weather._mist` a vánoční komíny `Smoke._chimneys` v původním censu vůbec nefigurovaly.
- **`RoadCar._process` (`seat.rotation`):** před případným odstraněním je nutné staticky i testem ověřit všechny cesty, které mění `car.rotation` mimo `pose()` a `CarParking._move()` (tažení rukou, parkování, restore, testy).
- **Godot interní náklady `queue_redraw()`:** i po O1 u `Cargo` (kde `_draw()` hned skončí) engine stále zpracuje `queue_redraw()`, emituje signál `draw` a vyčistí/ponechá prázdný `CanvasItem` příkazový seznam; zda tato režie na Androidu stojí za přesunutí guardu až před `queue_redraw()`, ukáže až měření.
