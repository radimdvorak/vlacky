# Společný stav světa

`Main.world_state` je jedna instance `WorldState` pro jedno otevřené kolejiště. Nevzniká globální singleton ani jiný model pro 2D, 3D nebo benchmark. `scripts/world_store.gd` nadále převádí dokončený svět do stejného JSON formátu, verze 22; datové snímky pohledů se neukládají.

## Vlastnictví a čtení

- `WorldState` vlastní kolekce tratí, vlaků, stanic, předmětů, staveb, výhybek a silničních vozidel. Obsah silnic, potoků, jezer a krajiny i společné prostředí a pauza mají rovněž jediného vlastníka.
- Staré vlastnosti `Main._tracks`, `_trains` a další jsou kompatibilní přístupy do těchto kolekcí. Silnice, voda a krajina mají injektovaný stejný model. Jejich vykreslovací cache a prostorové indexy zůstávají odvozené.
- Současná simulace vlaků a dopravy nadále používá existující uzly. Toto oddělení vlastnictví a rozhraní nepřepisuje jejich fyziku ani všechno kreslení. Převod jednotlivých simulačních entit na čisté datové objekty lze dělat postupně, bez změn veřejného rozhraní pro pohledy.

Nový pohled používá následující čtení:

| API | Výsledek |
| --- | --- |
| `read_geometry()` | Oddělené kopie křivek a transformací tratí, silnice, voda, krajina, stanice a stavby. Připravovat při vstupu nebo po editaci. |
| `read_trains()` / `read_train(id)` | Popis souprav, stav jízdy, směr a skutečné polohy každého vozu včetně lokomotivy. |
| `read_vehicles()` | Polohy, natočení, barvy a druhy vozů vlaků, volných vagonů, aut a autobusů. |
| `read_payloads()` | Polohy a druhy nákladu i cestujících, včetně ID přepravujícího vozu nebo autobusu. |
| `read_crossings()` | Okamžitý stav závor manuálních i odvozených přejezdů. |
| `read_heading_ahead(id, seconds)` | Natočení, které bude mít silniční vozidlo za danou dobu jízdy (v zatáčce podle její křivky, před křižovatkou podle plánované zatáčky); `NAN` u kolejových vozidel a neznámých ID. Používá ho kabina pro plynulé natáčení; simulaci nemění. |
| `read_switches()` | Poloha, vybraná větev a směr výhybek. |
| `edited(revision)` | Oznámení dokončené editace, načtení či Zpět/Znovu. Pohled může více oznámení sloučit do jedné obnovy. |

Záznamy jsou typované `RefCounted` objekty bez odkazů na uzly scény. Vrácené křivky i kolekce jsou oddělené kopie; změna dat pohledu nesmí změnit hru. Polohy vozidel se čtou přímo ze simulace, bez skládání nebo parsování JSON každý snímek. Běžná jízda nevyvolává oznámení editace.

ID záznamů jsou stabilní během života entity, včetně Zpět/Znovu, a slouží pro přiřazení grafických objektů a příkazů. Po načtení vzniknou nová ID; původní JSON vazby mezi objekty se nemění. Zobrazení musí odložit stará ID při výměně scény či načtení světa.

## Ovládání

Pohled mění hru přes příkazy koordinátoru, nikoli zápisem do záznamů:

- `Main.request_train_action(train_id, "honk")` zahouká a případně vypraví vlak; `"reverse"` požádá o opačný směr.
- `Main.request_switch_toggle(switch_id)` přepne dostupnou výhybku s kontrolou jejího zámku a s podporou Zpět/Znovu.
- Neplatné ID, neznámá akce nebo nedokončené jiné gesto vrací `false`. Pauza používá existující `set_simulation_paused()`.

Kamera a ovládací prvky patří konkrétnímu pohledu. Jejich vypnutí nesmí skrýt simulační entity ani zastavit společnou simulaci. Jedna instance `WorldState` zůstává stejná i při resetu a načtení do prázdného světa, aby se neztratila napojení na signály. `WorldStore.restore()` se stále volá jen nad prázdnou scénou; nejde o přidávání obsahu do již běžícího světa.

Vozidlové záznamy obsahují také ID trati a vzdálenost po ní, případně index silnice a její vzdálenost. Každý vagon zachovává svou skutečnou vazbu i přes výhybku. Geometrie poskytuje odvozené mosty a přejezdy ze stejných cache, které používá běžná hra; do JSON se nadále neukládají. `request_road_vehicle_action(id, action)` podporuje zahoukání, vypravení a přepnutí ručního zastavení auta či autobusu.
