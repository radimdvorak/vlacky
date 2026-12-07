# Společný stav světa

Platí pro `scripts/world_state.gd` a formát uložení `scripts/world_store.gd` (**`VERSION := 40`**). Celková mapa: [ARCHITECTURE.md](../ARCHITECTURE.md). Známé odchylky a plán oprav: [maintenance-audit.md](maintenance-audit.md) (sekce 3–4).

## Trvalý kontrakt

- `Main.world_state` je jedna instance `WorldState` pro jedno otevřené kolejiště. Není to globální singleton ani zvláštní model pro 2D, 3D nebo benchmark.
- **Vlastnictví:** `WorldState` vlastní kolekce (tratě, vlaky, stanice, předměty, stavby, výhybky, silniční vozidla, lodě, volné vagony), obsah silnic, potoků, jezer a krajiny, společné prostředí a pauzu. Vykreslovací cache a prostorové indexy v uzlech jsou odvozené a nejsou zdrojem pravdy.
- **Čtení:** 3D `WorldView` čte geometrii a entity přes DTO (`RefCounted` bez odkazů na uzly scény; vrácené křivky a kolekce jsou kopie, jejich změna nesmí změnit hru) a stav prostředí přímo z `WorldState`; UI/kamerový ovladač `view_mode.gd` navíc čte části `Main`.
- **Ovládání:** pohledy mění hru jen příkazy koordinátoru, nikdy zápisem do záznamů (viz níže).
- **Oznámení:** `notify_edited()` zvýší `revision` a vyšle `edited(revision)` po dokončené editaci, načtení nebo Zpět/Znovu. Pohled může více oznámení sloučit. Běžná jízda oznámení nevyvolává.
- **ID:** záznamy mají ID stabilní během života entity, včetně Zpět/Znovu. Po načtení vzniknou nová ID; JSON vazby mezi objekty se nemění. Zobrazení musí odložit stará ID při výměně scény nebo načtení.
- **Kamera a ovládací prvky** patří konkrétnímu pohledu. Jejich vypnutí nesmí skrýt simulační entity ani zastavit společnou simulaci.
- **Jedna instance** `WorldState` zůstává při resetu i načtení do prázdného světa, aby se nerozpojila napojení na signály.

## Čtecí API (`scripts/world_state.gd`)

| Metoda | Výsledek |
|---|---|
| `read_geometry()` | Kopie křivek a transformací tratí, silnic, vody, krajiny, staveb, stanic a výhybek. Volat při vstupu nebo po editaci |
| `read_trains()`, `read_train(id)` | Soupravy, stav jízdy, směr a polohy každého vozu včetně lokomotivy |
| `read_vehicles()` | Polohy, natočení, barvy a druhy vozů vlaků, volných vagonů, aut a autobusů; u silničních vozidel i index a vzdálenost na silnici, u vlaků ID trati a vzdálenost po ní |
| `read_payloads()` | Polohy a druhy nákladu i cestujících, včetně ID vozu nebo autobusu, který přepravuje |
| `read_boats()` | Polohy a stav lodí |
| `read_crossings()` | Okamžitý stav závor manuálních i odvozených přejezdů |
| `read_heading_ahead(id, seconds)` | Natočení silničního vozidla za danou dobu jízdy; `NAN` pro kolejová vozidla a neznámá ID. Simulaci nemění |
| `read_switches()` | Poloha, vybraná větev a směr výhybek |
| `scan_live_features()` | `FeatureScan` se závorami, depy, hřišti a zahradami v jednom průchodu |
| `read_depots()`, `read_chimneys()`, `read_locomotives()`, `read_playgrounds()`, `read_gardens()` | Vybrané předměty pro 3D pohled: depa, obsazené domy (klíče), lokomotivy se směrem a rychlostí, houpačky a kolotoče, růst zahrad |

Varianty `read_trains_run()`, `read_vehicles_run()`, `read_payloads_run()` a `read_switches_run()` vracejí stejná data bez obalu měřicí sondy `Probe`; `read_*()` je obaluje.

## Ovládání

Pohled mění hru přes příkazy v `Main` (`scripts/main.gd`, fasáda `request_*`):

- `request_train_action(id, action)`: zahoukání (`"honk"`) nebo otočení směru (`"reverse"`).
- `request_switch_toggle(id)`: přepne dostupnou výhybku s kontrolou zámku a podporou Zpět/Znovu.
- `request_road_vehicle_action(id, action)`: zahoukání, vypravení a ruční zastavení auta nebo autobusu.
- Neplatné ID, neznámá akce nebo nedokončené jiné gesto vrací `false`. Pauzu řeší `set_simulation_paused()`.

Uložení: `WorldStore.restore(world, data)` načítá svět přes `Main` (`main.gd:613`). Do JSON se nepíšou DTO ani odvozené cache (mosty, přejezdy, `rail_bridges`).

## Stav implementace a známé odchylky

Tato část se mění podle auditu; trvalý kontrakt výše se nemění bez aktualizace [ARCHITECTURE.md](../ARCHITECTURE.md).

- Dřívější text tohoto souboru uváděl formát JSON verze 22. Aktuální je **40**.
- `world_state.gd` (hlavička „No renderer or JSON IO“) nepřímo preloaduje renderer: `world_state.gd` → `boat.gd` → `view3d/world_view.gd` kvůli konstantě `View.SCALE` (audit A1, cyklus).
- `WorldState` zatím nezajišťuje všechna čtení: 46 souborů stále čte `world._*` přímo z `Main` (audit A2).
- `roads`, `streams`, `walkways` a `landscape` vytvářejí výchozí `WorldState.new()`, který `Main` přepíše při `_ready()` (`scripts/main.gd:433–448`). Shodu hlídá jen konvence, ne kód (audit A9).
- `tools/upload_probe.gd` je od Maintenance II-A (A12) plně izolován mimo `user://` a `res://` (vlastní dočasná složka pro `upload.cfg`, `upload_queue` i `legacy_upload.json`).
