# Maintenance VII-D – synchronizace 3D světa

Výchozí revize je schválené VII-C `7aa501f`. Měření používá dnešní produkční základ 100 % a vypnutý frame guard. Rozlišení z VII-C čeká na výtvarné rozhodnutí.

## Výchozí stav a metoda

Maintenance VI-E naměřila v `stress/near` na A7 vlastní `view.sync` kolem 5,9 ms ze zhruba 33,6 ms `main_update` se zapnutými atribučními sondami. Hodnota obsahuje vliv diagnostiky. VII-A oddělila pravidelné špičky obnovy přání. VII-B obnovu zlevnila a VII-C identifikovala samostatný vliv počtu pixelů. Srovnání v VII-D používá živá přání ze VII-B a stejný buffer v obou ramenech.

`regular/near` běží 22 s, pro percentily a podíly vynechává prvních 5 s. Čistý běh používá `hitch_gameplay` s `-HitchNoProbes` a vypnutou chůzovou animací. Vedle celých snímků vypisuje `main_update`. Samostatný 17s atribuční běh `regular/near` opakuje scénu se zapnutými sondami a vykazuje mediány `view.sync` a jeho částí.

Režim `a7sync` přebírá scény VII-C a při jediném rozlišení 1280 × 768 změří 18 s po 5 s zahřátí v každé scéně. První scéna má 5 lidí a 3 zvířata v záběru a vypnutou chůzovou animaci. Druhá má 24 lidí a 12 zvířat v záběru, obě skupiny animované a sdílený limit 16. Obě mají 56 položek nákladu, z nich 48 postav v celém světě. Každé rameno se stejnou kamerou obnoví dopravu ze stejného snapshotu. Wrapper ověřuje jízdu 13 vozidel, počet postav, animace i živá přání. Časy `view.sync` měří přímo a `ModelLOD.update` měří zvlášť. Vykázaná video paměť je údaj Godot rendereru v MiB.

Tablet je Samsung SM-T500, Compatibility, vždy `-Device` a `-KeepInstalled`. Balíček je `cz.vlacky.hra.benchmark`; screenshoty jsou vypnuté. Na PC slouží detailní sondy k atribuci. Časy sond se pro odhad plynulosti na A7 nepřepočítávají.

## Rozpad na PC

PC (RTX 4060 Laptop, Godot 4.7.2), `regular/near` a `stress/near`, 20 s se zapnutými sondami. Hodnoty v tabulce jsou průměry v ms na snímek. Sondy obsahují vlastní režii. Kontrolní běh `regular` měl `main_update` 3,94 ms bez sond a 5,23 ms se sondami, většinu rozdílu tvořila atribuce dopravy. Absolutní časy mezi relacemi na PC kolísaly; dopad samotné operace pochází z porovnání v jednom procesu.

| Část | `regular/near` | `stress/near` | Poznámka |
|---|---:|---:|---|
| `view.sync` celkem | 1,22 | 3,02 | 2 401 / 2 088 snímkových intervalů po 20 s |
| Vozidla: zápis transformace | 0,34 | 1,08 | z toho `pose_frame` 0,33 / —; při něm tečna 0,015, osy 0,25 (`regular`) |
| Vozidla: smyčka bez zápisu | 0,10 | 0,27 | klíč `PoseKey`, vytvoření modelu, smetení mrtvých |
| `read_vehicles` | 0,07 | 0,17 | DTO na vozidlo a snímek |
| Lampy vozidel | 0,02 | 0,05 | před přeskočením klíče, ale s interní stráží podle stavu |
| Payloady: `read_payloads` | 0,23 | 0,58 | DTO; vyhledání paluby se ve fixturách nikdy nezavolalo |
| Payloady: smyčka (porovnání a zápis) | 0,21 | 0,62 | zápis sám 0,05 / 0,15; zbytek porovnání klíče a čtení vlastníků |
| Payloady: příprava šatů a tvarů | 0,03 | 0,06 | v ustáleném stavu jen kontrola |
| Sken živých prvků | 0,07 | 0,08 | jeden průchod prvky na `sync` |
| Výhybky vč. čtení | 0,06 | 0,07 | zápis jen při změně úhlu |
| Závory, depa, hřiště, zahrady | 0,03 | 0,04 | všechny mají stráž změny; bez prvků okamžitý návrat |
| Čluny vč. čtení | 0,01 | 0,01 | fixtury čluny nemají (`read_boats` je jen volání) |
| Prostředí | 0,00 | 0,00 | v ustáleném stavu okamžitý návrat |
| `_apply_subject` | ≈0 | ≈0 | 8–12 volání za 20 s (vytvoření entit), 0,17–0,48 ms/volání |

Počty na snímek (`regular` / `stress`): vozidel přečteno 21,5 / 51,6, z toho přeskočeno klíčem 48 % / 35 %; payloadů přečteno 36 / 80, přeskočeno 60 % / 32 %. Po přibližném přepočtu tedy aktualizace zasáhla 11,2 / 33,5 vozidel a 14,4 / 54,4 payloadů na snímek. Kromě pohybu mohou zápis vyvolat i změny tvaru nebo stavu. Optimalizace výšky počet aktualizovaných položek ani jejich klíče nemění. Statika (`ensure_built`, podpis geometrie) se v ustáleném `sync` vůbec nepočítá — běží jen při špinavé geometrii. Rychlý přesun kamery nemá v `sync` žádnou kamera-závislou větev: přeskočení je nezávislé na kameře a návrat po přesunu stojí jen krájený průchod LOD mimo `sync` (`controller.model_lod` 0,01–0,02 ms/snímek, na A7 obdobně řízený), v profilované cestě tedy žádné dohánění transformací řízené kamerou nenastává. Animace chůze je v produkčním výchozím stavu vypnutá a naměřeně stojí nula (volání korekce výšky ani výběr slotů se nezavolala; samotný limit bez povolené techniky animaci nezapne). Tento rozpad na PC neměřil aktivní chůzi. V kontrolních ramenech VII-C na A7 se stejnými 36 postavami a 100% bufferem při zapnutí chůze do limitu 16 stoupl medián `view.sync` z 9,30 na 12,41 ms. Je to souhrnný rozdíl dvou krátkých běhů, včetně rozdílů mezi jednotlivými snímky. Samotné volby držitelů, materiály a korekce póz takto časově oddělit nelze. `ModelLOD.update` v obou případech zůstal na 0,03 ms.

## Dominantní část a změna

Uvnitř `pose_frame` tvoří osové výšky 76 % času (600 ms z 792 ms ve fixtuře `regular`), tečna 4 %. Všechna zvýšená silniční vozidla ve fixtuře jdou přesnou cestou (34 332 volání `road_height` za 20 s), protože jejich silnice mají úrovňové přejezdy. Změna se týká jen `scripts/view3d/infrastructure.gd`:

- `_build_road_calc()` na konci `configure()` (po usazení špánů, úrovní a podpor) předpočítá pro každou silnici délku, uzavřenost, dosah podpor a pro každý přejezd vztahy ke špánům (nejbližší hrana paluby, vzdálenost hrany, pokrytí palubou, poloměr uvolnění podpory). Volá se z `scripts/view3d/infrastructure.gd:213`.
- `road_height()` při připravené tabulce používá tyto hodnoty a jinak počítá původním způsobem (tabulka se staví až koncem `configure()`, takže volání během usazování jdou původní cestou).
- Tabulky se mažou se zbytkem silničních dat na začátku plného `configure()`; při zásahu cache (`configure` vrací dříve se stejným podpisem) zůstávají platné, protože silniční data se nemění.
- `pose_frame` a `_road_closed()` berou délku a uzavřenost z téže tabulky se stejným záložním výpočtem.

Změna je omezená na výpočet 3D výšky vozidel.
Paritní sonda porovnala nový a původní výpočet na čtyřech silnicích `regular` s 12 přejezdy a osmi špány od −25 po délku + 25 krokem 0,37. V 20 122 bodech byl maximální rozdíl 0,0. V 66 384 voláních ve stejném procesu klesla cena přesného `road_height` z 14,53 na 5,64 µs. Odhad 8–10 % na celý `view.sync` na PC vychází z podílu osových výšek. Plynulost A7 vyhodnocujeme přímo.

## A7 – potvrzení ABBA

A je základ s měřicí sondou. B přidává předpočet `1e103c7`. Pořadí je A, B, B2, A2. Baterie v opakované sérii měla 26,5–27,5 °C a Android hlásil termální stav 0. Obě APK opakují ty samé režimy, při opakování se používají původní exporty. U `regular/near` uvádím průměr draw calls, u davů medián. `main_update` je průměr měřeného okna.

| Scéna | Rameno | P50 / P95 / P99 (ms) | >40 / >50 ms | `view.sync` P50 (ms) | `main_update` (ms) | Draw calls | Video MiB |
|---|---|---:|---:|---:|---:|---:|---:|
| `regular/near` | A | 28,54 / 36,08 / 39,53 | 0,7 % / 0,0 % | — | 16,12 | 261,26 | 138,66 |
| `regular/near` | B | 28,43 / 35,63 / 38,50 | 0,3 % / 0,0 % | — | 15,30 | 261,26 | 138,66 |
| `regular/near` | B2 | 28,19 / 35,71 / 38,24 | 0,7 % / 0,0 % | — | 15,53 | 261,24 | 138,66 |
| `regular/near` | A2 | 28,53 / 35,87 / 38,14 | 0,5 % / 0,0 % | — | 15,86 | 261,24 | 138,66 |
| Smíšený dav 5 + 3 | A | 38,38 / 46,51 / 51,71 | 30,2 % / 1,3 % | 8,637 | 32,35 | 426 | 121,85 |
| Smíšený dav 5 + 3 | B | 38,61 / 47,11 / 51,56 | 31,8 % / 1,1 % | 7,555 | 32,37 | 426 | 121,85 |
| Smíšený dav 5 + 3 | B2 | 38,19 / 47,08 / 50,76 | 29,1 % / 1,3 % | 7,563 | 32,07 | 426 | 121,85 |
| Smíšený dav 5 + 3 | A2 | 38,36 / 46,49 / 51,71 | 33,7 % / 1,3 % | 8,569 | 32,47 | 426 | 121,85 |
| Hustý dav 24 + 12, limit 16 | A | 47,99 / 54,44 / 56,62 | 91,1 % / 25,9 % | 12,616 | 39,96 | 532 | 122,17 |
| Hustý dav 24 + 12, limit 16 | B | 48,13 / 54,96 / 60,42 | 90,8 % / 29,2 % | 11,411 | 40,20 | 532 | 122,17 |
| Hustý dav 24 + 12, limit 16 | B2 | 48,05 / 55,68 / 60,23 | 89,2 % / 27,0 % | 11,377 | 40,10 | 532 | 122,17 |
| Hustý dav 24 + 12, limit 16 | A2 | 48,41 / 55,21 / 58,84 | 91,0 % / 29,6 % | 12,575 | 40,34 | 532 | 122,17 |

- Samostatné atribuční běhy `regular/near` potvrdily pokles mediánu `view.sync` z 6,379 na 5,665 ms (−0,714 ms, −11,2 %). Samotné payloady zůstaly ve stejné oblasti (2,820 / 2,929 ms). Medián `controller.model_lod` zůstal 0,038 ms.
- Střed dvojice mediánů `view.sync` klesl u 5 + 3 z 8,603 na 7,559 ms (−1,044 ms, −12,1 %) a u 24 + 12 z 12,596 na 11,394 ms (−1,202 ms, −9,5 %). Všechna animovaná ramena měla v závěrečném vzorku 6 animovaných lidí a 10 zvířat. Počet draw calls a vykázaná video paměť zůstaly stejné v obou davových scénách.
- `regular/near` získal přibližně půl milisekundy v `main_update`. V davových scénách se zlepšení `view.sync` konzistentně nepromítlo do celého `main_update` ani P95. U hustého davu vyšel P99 v opakováních B 60,23–60,42 ms oproti 56,62–58,84 ms v A. Podíly nad 50 ms se překrývají. Tato krátká měření nerozlišují variabilitu konce rozdělení od regrese; celkovou plynulost proto nepovažuji za zlepšenou.

Rendererová paměť neměří velikost CPU tabulky. Předpočet má jednu délku a příznak na silnici a záznam na relevantní přejezd, tedy O(silnice + přejezdy). V PC `regular` to byly čtyři silnice a 12 přejezdů. Celkový PSS ani samostatné bajty GDScript kontejneru jsme neměřili.

## Funkční ověření a rozhodnutí

Nezávislé statické review provedl Claude Sonnet 5.5 v Antigravity nad skutečným diffem `7aa501f..632015f` a tělem původního `road_height`. Potvrdil pořadí výškových operací a životnost předpočtu přes `configure`. První pokus byl omezený nesprávnou revizí v read-only worktree a zákazem shellu; kontrolu jsme dokončili přímým předáním diffu. Riziko dvojí cesty nyní pokrývá trvalý test parity. Použitá oficiální sestavení Godotu mají single precision; vlastní double-precision sestavení jsme netestovali.

Cílená sada `view` prošla s 5 732 kontrolami. Finální `Full` prošel ve 14 sadách s 11 004 kontrolami a bez selhání. Android nástroje prošly 106 kontrolami. Nové případy ověřují vynechání či přidání přejezdu při rekonfiguraci stejné instance, přesnou paritu obou výpočtů u hrany paluby, potočního mostu a uzavřeného okruhu. Skok kamery testuje postavu, která mezitím ušla více než 60 px mimo záběr. Při prvním přiblížení je vidět v aktuální poloze a blízkém LOD; test pak ověřuje, že první aktivní nosič animace používá aktuální sílu pohybu.

Změnu ponechávám na experimentální větvi pro opakovaně prokázanou úsporu CPU. Přenos payloadů už přeskočí velkou část nezměněných položek. Zapnuté animace v davu zůstávají samostatným nákladem; žádnou simulaci ani aktualizaci podle výřezu jsme nepřidali. Změnu výkonu v živém lodním provozu tato fixtura neměří.

## Reprodukce na Galaxy Tab A7

~~~powershell
tools/experiment-3d-android.ps1 -Device <A7> -KeepInstalled -Fixture regular -Profile hitch_gameplay `
    -HitchViews near -FrameGuard off -HitchNoProbes -HitchWalkLimit 0 -NoScreenshots `
    -MeasureSeconds 22 -SteadyFromSeconds 5
tools/character-walk-android.ps1 -Device <A7> -KeepInstalled -WalkMode a7sync
~~~
