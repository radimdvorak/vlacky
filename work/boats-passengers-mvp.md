# Přeprava cestujícího plachetnicí

První hratelný převoz jedné postavičky mezi dvěma moly na jednom jezírku. Větev vychází z `feature/boats-piers` a nemění `main` ani původní větev mol.

## Co hráč zažije

Postavička položená na prkna si sama vybere jiné dosažitelné molo na stejném jezírku. Ukáže bublinku s plachetnicí a vlaječkou cílového mola. Plachetnice k němu připluje běžnou ověřenou trasou, zastaví a počká, až postavička dojde po prknech k bodu přestupu. Teprve potom ji nalodí. Postavička je vidět na palubě v mapě i ve 3D, loďka ji odveze k molu z vlaječky a vyloží na volné čekací místo. Po vylodění sama nežádá cestu zpět.

Přeprava funguje v režimu kotvy i volné plavby. Uživatelský `mode` zůstává stranou od dočasného provozu: ťuknutí na loďku během jízdy jen změní režim, ke kterému se má po dokončení vrátit, a cestu nezruší.

## Stavový automat

| Fáze | Co se děje |
|---|---|
| `""` | Volný provoz podle `mode`. Skenování pasažérů běží nejvýš jednou za 0,4 s. |
| `to_source` | Vybraná postavička s `trip_to` na jiné molo. Loďka použije `request_dock()` a jede k výchozímu molu. |
| `boarding` | Loďka stojí u mola. Postavička jde na `transfer_point()`; krátké okno `_board_grace` brání zrušení nástupu v témže snímku, kdy tween ještě nezačal. Po dokončení se postavička přesune na `Boat.load_item`. |
| `to_destination` | Cestující je na palubě. Cíl se bere z `_transfer_destination`, po načtení, Zpět/Znovu nebo přenesení lodi z `load_item.trip_to`. Loďka jede existující trasu a znovu použije `request_dock()`. |
| `stalled` | Dočasně neexistuje trasa. Loďka se zastaví, po jedné sekundě to zkusí znovu a případně zvolí jiné dosažitelné molo. |
| výstup | `docked_pier()` potvrdí cíl, cestující dostane `arrived = true`, `trip_to = null` a jde na volné čekací místo. Tím se uvolní místo v loďce i přepravní cíl. |

Používají se existující `Main.piers_at()`, `pier_route()`, `route_to_pier()`, `Pier.access()`, `entry_point()`, `waiting_points()`, `transfer_point()`, `Boat.request_dock()` a `Boat.docked_pier()`. Nevzniká druhý navigační algoritmus.

## Co zůstává zachované

- Jeden cestující na loďku, jedna autonomní loďka na jezírko. `Cargo` zůstává v `world._cargo`; na palubě je dítě `Boat` a `Boat.load_item` na něj ukazuje.
- Mazání a přesun mol: cíl se znovu ověří před nástupem i před vyloděním. Neplatný cíl se zahodí, zkusí se jiné dosažitelné molo; když není kam jet, loďka se vrátí na výchozí molo bez označení `arrived`, nebo cestující zůstane na palubě a čeká.
- Plné molo: cestující zůstane na palubě, dokud se na cílovém molu neuvolní místo. Nikdy se nepřekryje s dalším čekajícím.
- Mazání jezera: loďka ztratí vodu a zastaví, cestující zůstane uvnitř. Po obnovení vody se stav znovu vyhodnotí a uložená loďka se znovu stane autonomní.
- Zvednutí postavičky: `Boat.load_item` se uvolní, běžící nástup se zruší a postavička zůstane bezpečně na molu nebo na zemi.
- Zvednutí naložené loďky: cestující zůstane dítětem lodi. Po položení se trasa znovu vyžádá z uloženého cíle.
- Smazání loďky s cestujícím: `release_passenger_safely()` ho položí na volné molo, případně na zem. Nikdy nezmizí s hračkou. Stejná cesta se používá i při přetažení naložené loďky do koše, takže uložení zůstane validní.
- Zima a pauza zastaví loďku i servis; rozdělaná chůze po molu může doběhnout, ale nástup ani plavba nepokračují. Po oblevě nebo obnovení se přeprava dokončí.
- Uložení a načtení: formát světa je 35. Cargo má `parent = "boat"`, index `boat`, `arrived`; cíl mola už pokrývá existující `trip_stop`. Starší světy 34 se migrují prázdnou změnou a načtou se.
- Zpět/Znovu: automatická jízda nezakládá krok historie. Historie ukládá `arrived` a obnovuje `Boat.load_item`; ruční přenesení naložené loďky krok založí a Zpět vrátí i cestujícího.

## 2D a 3D

- 2D sedadlo je `Boat.SEAT_LOCAL` na zádi za stěžněm. Bublinka `boat<flag>` kreslí plachetnici s vlaječkou cíle.
- 3D používá `BoatModels.PASSENGER`, společný model postavičky z `model_lod.character()` včetně LOD a stejnou bublinku s plachetnicí, plachtou i vlaječkou cíle.
- Cestující se ve 3D kreslí jako živý `PayloadPose` s `support_kind = "boat"`; loďka a cestující se synchronizují v pořadí loďka → cestující, aby postavička nezaostávala.
- Skutečné rendery: čtyři stavy (čekání, nástup, plavba, výstup) ve čtyřech obdobích a večeru, ve 2D i 3D. Spouští se přes `tests/view_test.gd -- --boats-only --passenger-renders=<dočasná složka>`; výstup je v `%TEMP%\vlacky-passenger-renders-*`.

## Ověření

- `--boats-only`: 295 kontrol, 0 chyb. Pokrývá celou cestu A→B, oba režimy, přepnutí režimu během plavby, mazání a přesun mol, zvednutí postavičky, přenesení naložené loďky, smazání loďky, zimu, pauzu, mazání vody, ukládání čekajícího, nastupujícího i sedícího cestujícího a Zpět/Znovu.
- `Play`: 2039 kontrol, 0 chyb.
- `Full`: 3469 kontrol, 0 chyb.
- Renderovací scéna: 47 kontrol, 0 chyb, 40 snímků (4 stavy × 5 světel/období × 2 pohledy).
- Na tabletu ani telefonu se pro tuto změnu neměřil výkon; nejde o nové 3D modely ani novou každosnímkovou práci.

### Review a opravy

Nezávislý review našel a ověřil tyto opravy:

- Přetažení naložené loďky do koše nyní uvolní cestujícího stejně jako guma; dřív zůstal dítětem skryté lodi a uložení mělo neplatný index.
- Cíl se znovu ověřuje před zahájením i dokončením nástupu. Smazané cílové molo nástup zruší; smazané během plavby vrátí cestujícího na výchozí molo bez falešného `arrived`.
- Zaseknutá naložená loď už nehledá trasu každý snímek, ale jednou za sekundu.
- Po znovunakreslení jezera se autonomie uložené loďky přepočítá.
- Ruční položení svezené postavičky na molo zruší `arrived` a založí nové přání.
- Výstup volí skutečně volné místo včetně suchého vstupu; při plném molu počká na palubě a vyšlápne od bodu přestupu.
- Testovací pomocníci hlásí timeout místo tichého přeskočení a migrace 34 používá skutečný tvar světa s postavičkou na molu.

## Odložené

- Více cestujících, váhy a výběr cíle podle délky plavby.
- Samostatná chůze postaviček po molu a výběr cíle bez ručního položení.
- Usednutí na lavičku a jiná póza než stojící postavička.
- Brázda a animace plachty během přepravy v režimu kotvy.
- Značka servisního režimu ve 3D a výraznější odlišení „veze cestujícího“ od volné plavby.
