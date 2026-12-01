# Simulace stavění — současný stav

Ověřeno **2026-11-08**. Syntetické světy používají skutečný vstup viewportu, vypnuté ukládání a vlastní dočasné soubory; skutečné kolejiště se nemění. Verze základu je 0.2.2, opravy jsou zatím nevydané.

## Výsledek oprav

Všechny čtyři původní nálezy jsou opravené:

- **Uložení po zkrácení koleje:** odpojený port výhybky už neuchovává neplatný offset na živé koleji. Ukládací sada prošla (170 kontrol), včetně skutečného zápisu a načtení v temp.
- **Napojení silnic:** výpočet koncového průsečíku má stejné pořadí úseček při průběžné i úplné obnově. Cache zůstává zachována. Regrese ověřuje šest hran a oba výjezdy T.
- **Zpět po spojení tratí:** historie obnovuje porty výhybek i původ kolejí. Původní označení „po opravě“ bylo nepřesné: zamítnutá oprava nevytvořila historii a Zpět vracelo předchozí spojení. Samostatná regrese se dvěma cykly Zpět/Znovu prošla (5 kontrol).
- **Escape:** ruší kolej, odbočku, opravu i gumování. Následné uvolnění myši či prstu nezmění geometrii ani historii. Vstupní sada prošla (74 kontrol).

Přehrání původních vstupů bez nálezu:

- `tests/fixtures/construction/long-rail-document.json`: 60 operací, 130 kontrol.
- `tests/fixtures/construction/road-middle-join.json`: 4 operace, 8 kontrol.
- `tests/fixtures/construction/repair-undo.json`: 22 operací, 50 kontrol.
- `tests/fixtures/construction/rail-escape.json`: 1 operace, 3 kontroly.

Srovnatelný průzkum pěti seedů **731, 2026, 42, 1701, 99173**, po **40 operacích**: **200 operací, 448 kontrol, bez nálezu** (před opravami 11 nálezů). Myš i dotyk, zoom 40–250 %, Escape, druhý prst a ztráta fokusu. Strojový [souhrn](simulations/latest.json) obsahuje pokrytí a zdrojový commit.

## Ovládání a výkon stavění

Úplná regrese nového ovládání prošla (1620 kontrol). Po změně cache průsečíků prošla závěrečná integrační sada (830 kontrol), včetně devíti porovnání s úplným přepočtem: změna náhledu, zrušení, neplatný náhled, přeskládání silnic, změna a transformace koleje i smazání. Průzkum 200 operací byl znovu bez nálezu (448 kontrol). Náhledy pokládání, oko pro sledování, průběh přidržení, napojení a návrat do Ruky ověřeny skutečným renderem.

Závěrečné kontroly stavění a vstupu prošly (113 + 82 kontrol), včetně obnovy drženého náhledu po uvolnění koleje jiným vlakem a zrušení pokládání klávesou Escape bez změny světa či historie.

Samostatný seed **2026**, **60 operací / 135 kontrol**, bez nálezu před i po optimalizaci. Měření na PC, headless debug Godot 4.7.2, postupné instrumentované běhy bez souběžných testů:

- Smyčka v kroku 32: **667,00 → 350,61 ms** za celou operaci.
- Prodloužení v kroku 46: **434,78 → 217,64 ms**.
- Maximum operace v celé sekvenci: **667,00 → 448,25 ms**.
- Součet časů operací: **7,98 → 6,36 s**; obnova přejezdů v celé sekvenci **2,07 → 0,66 s**.

Příčina: každá změna náhledu znovu hledala průsečíky s kolejemi i na hotových silnicích. Nyní se geometrie nezměněných silnic znovu použije, při změně kolejí se invaliduje a voda dál rozhoduje mezi mostem a přejezdem. [Strojové srovnání](simulations/road-profile-comparison.json).

Jde o instrumentované časy celých operací včetně kontroly stavu a zápisu reportu; **nejsou to časy snímků, GPU ani benchmark tabletu**. Starší maximum 10,16 s pocházelo ze souběžné ověřovací zátěže a není s tímto měřením srovnatelné. Pro tablet zůstává otevřené ověření odezvy během hraní a další profilování plánování a kontrol překryvů. Provoz vozidel, voda a terén mohou rozšířit generované scénáře.

## Použití

```powershell
.\tools\simulate_building.ps1 -Seeds 731,2026,42,1701,99173 -Steps 40
.\tools\simulate_building.ps1 -Seeds 2026 -Steps 60
.\tools\simulate_building.ps1 -Seeds 2026 -Steps 60 -ProfileRoads
.\tools\simulate_building.ps1 -Replay tests\fixtures\construction\road-middle-join.json -Render
.\tools\simulate_building.ps1 -SelfTest
```

Engine se vybírá přes `-Godot` nebo `GODOT_CONSOLE`. Profil `Simulation` je průzkumný a zůstává mimo regresní `Full`; nález vrací nenulový kód. `-Replay` přehrává původní souřadnice a pohled. Numerická tolerance je 0,01 bodu; kamera a živá volba výhybky nepatří do stavební historie. Zamítnutý tah sám o sobě není chyba.

Výstupy v systémovém temp: `report.json`, vstupní prefix zapsaný před operací, replay a snímky stavu; při `-Render` také PNG. Generátor: `tests/simulation/actions.gd`, pravidla: `tests/simulation/audit.gd`, vstup a evidence: `tests/building_simulation_test.gd`.
