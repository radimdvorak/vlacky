# Stavební pomůcky

Experiment vychází z `main` na `135bcea`. Mřížka pomáhá kreslit pravoúhlé ulice a pravidelně stavět domy. Magnet nabízí umístění s vchodem ke komunikaci. Každá pomůcka začíná při prvním spuštění vypnutá a její stav se ukládá v zařízení do `graphics.cfg` (`[building_aids]`) mezi spuštěními nezávisle na světě. Položení nebo přesun zapíše obvyklé souřadnice a natočení do společného světa pro mapu a 3D. Starší světy se načítají beze změny formátu.

## Ovládání

Mřížka a Magnet mají pevné pozice ve vodorovném panelu nad dvojicí Zpět a Znovu. Panel sleduje dvojici i v zalomené liště. Chodník u silnice je třetí slot za Mřížkou; skrytý Magnet nezanechá mezeru. Při výběru nástroje se zobrazí jen relevantní tlačítka. Přepnutí pomůcky zachová nástroj a nepatří do historie Zpět a Znovu. Při otevřené podnabídce mají její prvky přednost. V kině a 3D se pomůcky skryjí. Dotyk během pauzy nejprve obnoví hru podle stávajícího ovládání. Teprve další dotyk ovládá pomůcku.

| Nástroj | Mřížka | Magnet | Chodník u silnice |
| --- | --- | --- | --- |
| Silnice | Ano | Později | Ano: vypnuto, vpravo, oboustranně |
| Lesní cesta, chodník | Ano | Později | — |
| Chalupa, městský dům, statek | Ano | Ano | — |
| Ruka při přesouvání domu, zahrady, hřiště a lampy | Později | Ano | — |
| Zahrada, hřiště, lampa | Ano | Ano | — |
| Koleje | Zvážit později | — | — |
| Stanice, zastávky, parkoviště, depo, čerpací stanice a molo | — | Stávající podmínky umístění | — |
| Krajina, voda, vegetace, vozidla, zvířata, postavičky a Ruka bez domu | — | — | — |

## Etapy a využití kódu

### A. Ovládání a mřížka pro komunikace

`scripts/toolbar.gd` už řeší vlastní kresbu ToolButton, kontrast, nástrojové podnabídky a záchyt vstupu přes `contains`. Sloty se mají řídit horní hranou skutečné spodní lišty a její škálou. Oddálená mapa má zobrazovat řidší násobky základního kroku. Kreslí se jen viditelný výřez.

`scripts/main.gd` má společný plán silnice pro náhled i dokončení. U chodníků už mají přednost kotvy u dveří, konce a existující průběh. Mřížka má dodat pravoúhlý tah do stávajících plánovačů. Napojení se hledá z polohy prstu před zaokrouhlením, i když výsledný krátký přechod musí být šikmý. Vyhlazení, průjezdnost, přejezdy a kontroly překážek zůstávají součástí plánovačů.

Vozovka má šířku 52 jednotek, chodník 20. Chalupa i městský dům mají pohledovou šířku 96, statek 132 a půdorys statku 104. Porovnat 96, 120 a 144 jednotek. Hustší síť dovolí bližší pravoúhlé odbočky, 144 jednotek poskytne volné místo i mezi pohledovými obrysy sousedních statků. V mapě posoudit, jak velký je posun pod prstem při současném zoomu.

### B. Mřížka pro domy

Zaokrouhlit střed na uzel a natočení na násobek 90°. Zachovat běžné ovládání úchytu pro volné otočení. `_update_feature` nastavuje transformaci náhledu a `_finish_feature_placement` už z ní přebírá výsledek. Zkontrolovat vodu, silnice a ostatní překážky včetně stávajících staveb. Ověřit rozestupy všech tří typů.

### C. Magnet pro domy

Stanice a zastávky ukazují, jak vzorkovat polohu a směr komunikace bez vlastního modelu. Jsou ale na své koleji či silnici závislé i po umístění. Pro dočasný náhled domu je vhodnější vzor místního dotazu a odsazení u lampy. Silnice a lesní cesty mají segmenty v silničním indexu, chodníky mají vlastní index. Použít jejich lokální dotazy. Hledat na straně prstu, natočit osu vchodu k místnímu směru komunikace a odsadit ji měřeným půdorysem i šířkou komunikace. Při podobné vzdálenosti dát přednost chodníku, potvrdit jen platný a blízký výsledek. Rozdílný dosah pro zachycení a uvolnění a preference poslední platné komunikace omezí přeskakování. Náhled ukáže polohu domu a jemnou značku u komunikace.

Po zapnutí obou pomůcek použít na komunikaci pravidelnou vzdálenost podél její osy. Pokud je pravidelný bod daleko nebo zablokovaný, vyzkoušet blízké spojité přichycení a pak platné umístění ve světové mřížce. Dům se smí položit bez komunikace, pokud to dovolí obvyklé kontroly. Kontrolovat i souběžnou komunikaci a sousední stavby, aby kandidát vytlačený mimo silnici neskončil ve vedlejším chodníku nebo jiném domě.

### D. Magnet při přesouvání

Použít stejný výpočet v náhledu Ruky se zachováním místa úchopu a původní orientace při uvolnění magnetu. V okamžiku uchopení se dům nepohne. Zrušení, přechod pohledu, guma, koš a historie mají používat stávající cestu pro manipulaci s objektem.

## Ověření a otevřené otázky

- Vizuální scéna kombinuje nepravidelnou vesnici, pravoúhlou čtvrť, nádraží, souběžný chodník, zatáčky a místa s blokovaným přichycením. Projít všechny čtyři kombinace v mapě a výsledný svět v herním 3D se zapnutými LOD modely.
- Zkontrolovat malá okna, světle i tmavě, víceřádkovou lištu, dotyk během tahu, nabídky, pauzu, kino i návrat z 3D. U asistovaného pokládání a přesunu porovnat náhled s výslednou transformací a ověřit Zpět, Znovu, zrušení a round trip uložení.
- Rozšíření průzkumné simulace má smysl po stabilizaci ovládání. Použít stejné deterministické scénáře jako pro volnou stavbu a zapínat pomůcky přes stejný vstup jako ve hře.
- Pro míru pravidelnosti ještě posoudit odstup statku od krajnice, přechody mezi rovnoběžným chodníkem a silnicí a chování při napojení na velmi krátký úsek. Čitelnost tlačítek a přichycení ověřit s dítětem.
- Odezvu aktivního 2D stavění na Galaxy Tab A7 popisují výsledky níže. Zbývá zopakovat stejnou scénu na Moto G73 a samostatně změřit chodník a velmi dlouhý tah.

## Výsledky

### A a B. Mřížka pro cesty a domy

- V Godotu 4.7.2 byly vykresleny rozteče 96, 120 a 144 na pravoúhlém silničním okruhu a rozteče 120 a 144 u všech tří druhů domů. Výchozích 120 udržuje posun tahu menší. Statky na vedlejších uzlech mají při 120 těsné pohledové obrysy. Při větší rozteči nebo vynechání uzlu je kolem nich více místa. Při oddálení čáry zeslábnou.
- Návrat po poslední části rozkresleného tahu ji zkrátí. Napojený silniční okruh se v kontrolním scénáři uložil se stejnou délkou 1524,016 jednotky při zapnuté i vypnuté mřížce. Krátké korektní napojení chodníku funguje, i když obě polohy prstu spadnou do stejné buňky.
- Cílené sady `building` a `world_input` prošly po etapě A (566 kontrol), po etapě B (584) i po opravě návratu po tahu (587). Záběry A a B byly pořízeny z reálného herního viewportu.
- Nezávislé statické review provedl Claude Sonnet 5.5 v Antigravity. Porovnáním s vypnutou mřížkou se nepotvrdilo odmítnutí směru tahu od existujícího konce. Potvrzený vratný úsek se opravil v `55192cf`. První pokus o review zastavil Relay při přístupu ke Gitu v režimu jen pro čtení. Review pak proběhlo bez zápisů ze samostatného worktree.

### C a D. Magnet a přesun domu

- Magnet hledá segmenty silnic, lesních cest a chodníků v jejich prostorových indexech. Při podobné vzdálenosti upřednostní chodník. Odsazení vychází z šířky povrchu a půdorysu. Rozteč 120 se při zapnuté Mřížce měří podél skutečné trasy. Je-li pravidelný bod obsazený nebo příliš daleko, zkouší Magnet blízkou spojitou polohu.
- Asistované umístění navíc kontroluje skutečný natočený půdorys u ostatních domů, chodníků a kolejí. Výchozí volné stavění používá dosavadní pravidla. U tunelu je nová kontrola pouze vzorkovaná v rozích a středu půdorysu.
- V Ruce se tlačítko Magnet zobrazí po skutečném začátku přesunu domu. Nastavení jde změnit druhým dotykem přímo na něm. Druhý prst jinde spustí obvyklé gesto a přemístění zruší. Při uvolnění magnetu v Ruce se náhled vrátí k úhlu, v němž byl domek uchopený.
- Etapa C prošla na samostatné revizi profilem Full (5 358 kontrol). Po etapě D prošly `building`, `world_input` a `world_store` (934 kontrol), včetně navrácení transformace domku přes Zpět a Znovu a uložení a načtení bez změny formátu.
- Claude Sonnet 5.5 nenašel v B, C ani D potvrzenou závadu P1 nebo P2. Review potvrdilo prioritu platného přichycení a upozornilo na přísnější kontroly při asistovaném umístění, volnější rozestup při obsazeném bodu a běžné rušení rozpracovaného tahu při vstupu do prostoru ovládání. Tyto volby jsou popsané v ovládání a návrhu.
- Ověření velmi nízkého okna 568 × 320 našlo překryv Mřížky s horní nabídkou. Po úpravě se sloty podle prostoru vejdou nad lištu nebo těsně vedle ní. V oknech 568 × 320 a 360 × 270 automatizovaná kontrola ověřuje oddělené zásahy a stejný slot Mřížky při skrytém Magnetu. Skutečný render ve světlém vzhledu byl pořízen při 568 × 320.
- Reprodukovatelná krajina a všechny čtyři kombinace náhledu jsou v nástroji `tools/building_aids_capture.gd`. Potvrzený dům se objeví ve skutečném 3D nadhledu s herními LOD modely. Podoba čtyř nastavení se ověřuje stejnou polohou vstupu a stejným výřezem mapy.

```powershell
& $godot --path . --resolution 1600x900 --script res://tools/building_aids_capture.gd -- "--out=$env:TEMP/vlacky-building-aids-captures"
```

### Výkonová sonda

Používat syntetický svět s 32 auty a 5 vlaky, běžné časování a opakované stejné vstupy. Sonda měří synchronní zpracování vstupu i P95 celého snímku. Mezi tahy jsou volné snímky, protože hra během aktivního dotyku dočasně přerušuje silniční provoz. Průjezd aut a vlaků se ověřuje ujetou vzdáleností. Ve Windows byl P95 při tahu silnice s mřížkou před opravou 71,8–74,5 ms a po ní 22,2–26,9 ms ve stejném vstupu, vždy ze tří opakování. Synchronní zpracování vstupu kleslo z 53,3–55,4 ms na 12,8–13,6 ms. Hranice mezi dvěma řádky dříve vyvolávala opakované pravoúhlé zlomy a zatěžovala kontroly průjezdnosti a překážek. Hysteréze přidává 20 % kroku k prahu mezi buňkami u silnic, lesních cest i chodníků. K napojování nadále slouží původní poloha prstu. P95 2D sondy sleduje časy snímků při stavění v syntetické scéně.


Galaxy Tab A7 (SM-T500, Adreno 610, logický výřez 1280 × 768, zoom 0,8) dokončil všech 15 případů sondy nad herním kódem z `beab81e`. V každém případě se ověřil pohyb aut i vlaků. Tabulka udává rozsah tří P95 v milisekundách. Snímky zahrnují tah i volné intervaly. Čas vstupu měří synchronní zpracování události.

| Režim | P95 snímku | P95 při držení | P95 vstupu |
| --- | ---: | ---: | ---: |
| Silnice bez pomůcek | 79,0–84,0 | 80,1–87,4 | 40,1–40,2 |
| Silnice s Mřížkou | 85,0–107,9 | 110,3–113,1 | 55,3–55,6 |
| Dům bez pomůcek | 30,9–34,9 | 20,7–24,1 | 2,17–2,22 |
| Dům s Magnetem | 32,2–33,4 | 21,5–23,0 | 2,13–2,18 |
| Dům s oběma | 33,1–34,1 | 20,9–22,5 | 2,14–2,14 |

Náhled domu měl v této scéně podobný náklad ve všech měřených režimech. Pomalý je už volný tah silnice a mřížka mu přidává práci. Měření samostatného chodníku, dlouhého tahu, Moto G73 a pohodlí při hraní s dítětem zůstávají otevřené. Benchmarkový balíček zůstal na Galaxy Tab A7 nainstalovaný.

### Rozpad silničního náhledu na Galaxy Tab A7

[Scénáře a reprodukce profilu](../tools/road_preview_diagnostics/README.md)

Základ je `400f7cb` s dočasnou instrumentací v izolovaném benchmarku. Stejný dotyk prochází herním vstupem při běžném časování v syntetické scéně s 32 auty a 5 vlaky. Při zoomu 0,8 se opakuje vodorovný tah s mírným zvlněním a zrušením. Měření odděluje samotné pohyby prstu od přiložení, zrušení a snímků bez dotyku. Níže jsou rozsahy průměrů v ms na pohyb prstu ze tří opakování po 112 událostech u existující sítě. Vnořené úseky se započítávají jen jednou.

| Fáze | Volný tah | Mřížka |
| --- | ---: | ---: |
| Vedení tahu a výpočet geometrie | 0,18–0,19 | 0,17–0,18 |
| Hledání a výpočet napojení | 1,89–1,92 | 1,70–1,72 |
| Vyhlazení a spojení křivek | < 0,01 | ≈ 0,02 |
| Kontroly platnosti včetně zvýraznění překážek | 0,84–0,85 | 2,41–2,42 |
| Obnova odvozené silniční sítě | 18,93–19,08 | 18,97–19,06 |
| Z toho průběh mostů nad vodou | 12,05–12,11 | 12,05–12,09 |
| Příprava 2D kresby silnic na CPU | 34,66–35,03 | 34,72–34,87 |
| Z toho mostní zábradlí | 16,79–16,87 | 16,81–16,82 |

P95 celého snímku při pohybu je 81,0–92,6 ms ve volném tahu a 110,8–114,9 ms s Mřížkou. P95 synchronního zpracování pohybu je 22,6–24,5 ms a 50,9–51,1 ms. U mřížky dosahuje samotné zvýraznění překážek při neplatném návrhu P95 25,7–25,8 ms. Na místě mimo existující síť stojí kontroly platnosti v jediném kontrolním běhu v průměru 17,7 ms volně a 20,6 ms s Mřížkou, převážně kvůli kontrole objektů podél nového úseku.

Kontrolní běh se skrytou vrstvou silnic ukázal P95 celého snímku 51,1 ms volně a 74,2 ms s Mřížkou. Po vynechání obnovy náhledu klesl P95 vstupu na 3,6 ms a 32,2 ms. Oba zásahy sloužily k ověření příčiny v sondě. Čas přípravy kresby měří práci skriptu na CPU, přesný čas GPU sonda neměří.

#### Opětovné použití vypočtených úseků mostů

Mezi pohyby prstu lze znovu použít úseky mostu, když se shodují body téže silnice a vodní index od předchozího výpočtu zůstal stejný. Změněné a nově kreslené úseky se vyhodnocují běžným způsobem.

| Čas při pohybu u sítě v ms | Volný tah před | Volný tah po | Mřížka před | Mřížka po |
| --- | ---: | ---: | ---: | ---: |
| Průměr výpočtu průběhu mostů | 12,05–12,11 | 0,07–0,08 | 12,05–12,09 | 0,07–0,08 |
| Průměr celé obsluhy vstupu | 21,9–22,1 | 10,4–11,0 | 23,2–23,4 | 11,7–12,0 |
| P95 celé obsluhy vstupu | 22,6–24,5 | 11,0–12,7 | 50,9–51,1 | 39,4–39,6 |
| P95 celého snímku | 81,0–92,6 | 67,7–81,1 | 110,8–114,9 | 98,8–101,9 |

Každý rozsah vychází ze tří opakování. Běhy před úpravou a po ní proběhly po celých sadách, pořadí režimů se uvnitř každé sady střídalo. Počet platných a zamítnutých náhledů, maximální počet bodů náhledu a počet kontrol objektů se shodovaly. Po úpravě nadále dominuje příprava 2D kresby silnic. Při mřížce u sítě navíc zůstávají špičky při zvýraznění překážek.

V jednorázovém kontrolním běhu mimo síť klesl průměr obsluhy vstupu z 43,7 na 32,4 ms volně a z 45,0 na 33,4 ms s Mřížkou. P95 celého snímku v tomto běhu klesl ze 198,3 na 190,1 ms a ze 175,1 na 165,3 ms. U domu zůstal P95 vstupu napříč režimy kolem 2,2–2,3 ms. Ve volném provozu bez vstupu byl P95 snímku 33,9 ms před úpravou a 33,4 ms po ní.

A7 měřil prototyp se stejnou podmínkou opětovného použití jako `1993779`. Produkční verze předává příznak náhledu přímo ve volání. Na Windows prošla všech 15 případů sondy s kontrolou shody proti plnému výpočtu. Testy pokrývají změnu vody včetně jejího náhledu, změny pořadí a geometrie silnic, neplatný náhled, zrušení, mazání a obnovení přes Zpět. Dvě gesta v Play končila na panelu pomůcek. Posun jejich puštění na mapu obnovil původní scénáře křižovatek a mostů se stejnými kontrolami.

Po integraci prošel Play s 2 956 kontrolami a Full s 5 447 kontrolami v 11 sadách. Krátká stavební simulace se zapnutým profilem silnic prošla 10 kontrolami (seed 731, pět kroků). Vedoucí zkontroloval diff pracovníka a cesty invalidace pro změnu vody, náhled, mazání a Zpět bez potvrzené regrese. Samostatný pokus o review v Antigravity zastavila kvóta modelu Claude.

### Příprava ke sloučení

Nezávislé review od Codex Sol 6.2 porovnalo `5b16baa` s `main` na `135bcead`. Našlo tři závady opravené v `5fc4635`: tah začatý na mapě pokračuje pod panelem, vypnutí Magnetu druhým dotykem překreslí jeho značku a uložení pomůcek zachová obsah špatně čitelného `graphics.cfg`. Play opět používá oba původní konce tahů. Nové cílené kontroly nejprve reprodukovaly závady a po opravě prošly. Následné nezávislé review potvrdilo opravy všech tří bodů.

Play na `5fc4635` prošel 2 956 kontrolami a Full 5 460 kontrolami v 11 sadách. `origin/main` na `135bcead` je předkem kandidáta.

#### Produkční srovnání na A7

Galaxy Tab A7 změřil `135bcead` a produkční `5fc4635` se stejnou verzí [benchmarkového driveru](../tools/road_preview_diagnostics/README.md#srovnání-herních-revizí). Driver předává stejná dotyková gesta hernímu vstupu. Výpočty hry nejsou instrumentované. Každý režim prošel třemi opakováními, v každém se počítá 112 pohybů prstu. Ověřil se pohyb aut i vlaků. Tabulka uvádí rozsahy P95 v ms pouze pro pohyby prstu.

| Scéna | Revize a režim | P95 snímku | P95 vstupu | Platné / neplatné |
| --- | --- | ---: | ---: | ---: |
| U sítě | Původní `main`, volně | 80,4–87,5 | 22,27–22,36 | 108 / 4 |
| U sítě | Experiment, volně | 66,7–73,0 | 10,64–10,73 | 108 / 4 |
| U sítě | Experiment, Mřížka | 97,9–99,9 | 38,63–38,96 | 104 / 8 |
| Mimo síť | Původní `main`, volně | 180,0–181,8 | 64,18–64,69 | 112 / 0 |
| Mimo síť | Experiment, volně | 169,4–170,5 | 52,78–53,17 | 112 / 0 |
| Mimo síť | Experiment, Mřížka | 159,1–163,5 | 55,72–55,97 | 112 / 0 |

Volný tah je v obou scénách rychlejší než na původním `main`. Mřížka má u sítě více zamítnutých náhledů a nákladnější špičky při zvýrazňování překážek. Mimo síť ukazuje nižší P95 celého snímku a o něco dražší zpracování vstupu než volný tah v experimentu. P95 snímku při umisťování domu byl na původním `main` 20,7–21,0 ms a v experimentu 20,4–22,8 ms napříč třemi režimy. Srovnání vychází ze syntetické zátěže na jednom tabletu. Další měření a samostatné optimalizace jsou v [plánu](../PLAN.md#stavební-pomůcky).

### Ověření etap A–D

- `tests/run.ps1 -Profile Play` prošel všemi 2 956 kontrolami. Závěrečný `tests/run.ps1 -Profile Full` prošel 5 408 kontrolami v 11 sadách na `5602839`. Automatizované scénáře pokrývají tlačítka a dotyk, geometrii a napojení, kolize, zrušení, přesun, Undo/Redo a kompatibilní uložení.
- Poslední nezávislé review oprav rozložení a mřížkových tahů nenašlo potvrzenou regresi P1 ani P2. V nejmenších neověřených oknech může tlačítko zmenšit nedostatek místa. Velmi dlouhý rozmáchlý tah stále přepočítává geometrický plán během každého pohybu.

### Cache 2D kresby silnic a předfiltr překážek (A7)

Commit `c600641` přidal do `scripts/road_art.gd` a `scripts/roads.gd` cache vypočtené 2D geometrie committed silnic a jejich mostů (obrysy, čárky, prkna, zábradlí a sloupky) a AABB předfiltr stanic a objektů v `can_add` a `find_blockers`.

Galaxy Tab A7 (`SM-T500`, `R9TR30LB53J`, `-KeepInstalled`, skutečné časování `realtime`, 3 opakování po 112 pohybech prstu, ověřený pohyb 32 aut i 5 vlaků) porovnal `088a7e0200877c240d8cd8f5a2446dbebf717434` (`APK SHA-256: 7dd754fc…`) proti `c600641` (`APK SHA-256: e4dadcd1…`) se shodným driverem `tools/building_aids_benchmark.gd` (`SHA-256: 4E2A3B2E…09F72`). Tabulka udává rozsahy P95 v ms pouze pro pohyby prstu:

| Scéna a režim | P95 snímku před | P95 snímku po | P95 vstupu před | P95 vstupu po | Platné / neplatné |
| --- | ---: | ---: | ---: | ---: | ---: |
| U sítě, volně (`road_off`) | 73,3–75,2 | 57,8–63,0 | 10,7–12,6 | 10,7–10,8 | 108 / 4 |
| U sítě, Mřížka (`road_grid`) | 97,3–102,5 | 76,6–80,8 | 38,8–39,0 | 29,2–30,0 | 104 / 8 |
| Mimo síť, volně (`open_road_off`) | 168,2–170,1 | 133,6–135,2 | 52,7–52,8 | 27,7–27,9 | 112 / 0 |
| Mimo síť, Mřížka (`open_road_grid`) | 159,0–161,6 | 127,9–128,1 | 55,8–56,1 | 27,0–27,4 | 112 / 0 |
| Dům (volně / Magnet / oba) | 20,9–22,5 | 19,8–23,0 | 0,4–1,6 | 0,4–1,6 | 60/52, 88/24, 92/20 |

Ekvivalence kresby (volání po volání) i validace (`can_add`, `find_blockers`) byla ověřena v `tests/building_test.gd` (`building` 637 kontrol, `Full` 5 578 kontrol, 0 selhání). Zbývající čas kresby při náhledu připadá hlavně na opakovanou triangulaci křivek v `BatchCanvas` každý snímek.

### Doplňující měření 2D stavění na A7 (chodník, dlouhý tah, lampy)

Na stejné konfiguraci Galaxy Tab A7 (`SM-T500`, `R9TR30LB53J`, `-KeepInstalled`, `realtime`, 32 aut, 5 vlaků, zoom 0,8, 3 opakování po 112 pohybech prstu) nad `20f2820` (`APK SHA-256: 7e321777…`) byly samostatně změřeny chodníky u sítě, dlouhé řady lamp (až 9 lamp v tahu) a velmi dlouhý tah silnice v otevřeném prostoru (~1 275 jednotek přes celou šířku výřezu):

| Scéna a režim | P95 snímku (ms) | P95 vstupu (ms) | Max vstupu (ms) | Platné / neplatné | Max lamp |
| --- | ---: | ---: | ---: | ---: | ---: |
| Chodník u sítě, volně (`walkway_off`) | 20,1–21,8 | 0,56–0,58 | 0,6 | 112 / 0 | — |
| Chodník u sítě, Mřížka (`walkway_grid`) | 20,1–23,5 | 0,38–0,39 | 0,4 | 84 / 28 | — |
| Řada lamp u silnice, Mřížka + Magnet (`lamp_row_road`) | 23,1–24,8 | 5,19–5,30 | 6,6 | 112 / 0 | 9 |
| Řada lamp na mřížce mimo trasu (`lamp_row_grid`) | 22,8–23,7 | 5,08–5,16 | 5,5 | 112 / 0 | 9 |
| Velmi dlouhý tah silnice, volně (`long_road_off`) | 181,9–185,4 | 74,25–74,72 | 77,7 | 112 / 0 | — |
| Velmi dlouhý tah silnice, Mřížka (`long_road_grid`) | 159,9–160,5 | 60,46–60,88 | 68,9 | 112 / 0 | — |

Chodníky (≈ 20–23 ms snímek, < 0,6 ms vstup) i dlouhé řady lamp (≈ 23–25 ms snímek, ≈ 5 ms vstup) jsou na A7 zcela plynulé.

#### Optimalizace dlouhého silničního tahu (`39322fb`)

Commit `39322fb` oddělil lehkou invalidaci `Landscape.invalidate_road_preview()` (při náhledu silnice nepřestavuje `_rail_buckets` ani B-lite krajnice `_railside_dirty`), znovupoužil `Curve2D` nezměněných silnic v `RoadNetwork.rebuild()`, a přidal přeskok prázdných překážek a cache délky/počtu bodů v `can_add`/`find_blockers`. Stejný 18případový běh na Galaxy Tab A7 (`APK SHA-256: 17fb9fab…`) proti `20f2820` (`7e321777…`):

| Scéna a režim | P95 snímku před | P95 snímku po | P95 vstupu před | P95 vstupu po | Platné / neplatné |
| --- | ---: | ---: | ---: | ---: | ---: |
| Velmi dlouhý tah silnice, volně (`long_road_off`) | 181,9–185,4 | 126,3–128,3 | 74,25–74,72 | 71,66–71,95 | 112 / 0 |
| Velmi dlouhý tah silnice, Mřížka (`long_road_grid`) | 159,9–160,5 | 106,8–107,3 | 60,46–60,88 | 57,74–58,16 | 112 / 0 |
| Chodník u sítě (`walkway_off` / `walkway_grid`) | 20,1–23,5 | 20,5–23,2 | 0,38–0,58 | 0,38–0,57 | 112/0, 84/28 |
| Řada lamp (`lamp_row_road` / `lamp_row_grid`) | 22,8–24,8 | 23,2–24,9 | 5,08–5,30 | 5,08–5,22 | 112 / 0 |

Zrychlení o **53–56 ms P95 na snímku (−31 až −33 %)** ověřil na `39322fb` i celý profil `Full` (5 603 kontrol, 0 selhání).

#### Měření automatických chodníků podél silnic (`f80766f`)

Na Galaxy Tab A7 (`SM-T500`, `R9TR30LB53J`, `-KeepInstalled`, `realtime`, 32 aut, 5 vlaků, zoom 0,8, 3 opakování po 112 pohybech prstu, `APK SHA-256: 5AC8841E485F0219…`) byl změřen silniční tah se zapnutým oboustranným chodníkem (`sidewalk_mode = 2`) proti vypnutému (`0`):

| Scéna a režim | P95 snímku (ms) | P95 vstupu (ms) | Snímky s náhledem chodníků | Platné / neplatné |
| --- | ---: | ---: | ---: | ---: |
| U sítě, Chodník vypnut (`road_sidewalk_off`) | 54,3–61,7 | 8,3–8,5 | 0 / 112 | 108 / 4 |
| U sítě, Oboustranný (`road_sidewalk_2`) | 55,7–56,6 | 8,4–8,7 | 0 / 112 | 108 / 4 |
| Mimo síť, Chodník vypnut (`open_sidewalk_off`) | 77,5–85,9 | 25,6–27,4 | 0 / 112 | 112 / 0 |
| Mimo síť, Oboustranný (`open_sidewalk_2`) | 86,9–88,6 | 32,7–33,0 | 104 / 112 | 112 / 0 |

Plánovač `RoadSidewalks.plan()` s živým náhledem přidává v otevřené krajině +6 až +7 ms na vstupu (+3 až +9 ms na snímku), při vypnutém režimu má nulový dopad. Ověřeno profilem `Full` (5 714 kontrol, 0 selhání) a srovnávacími 2D/3D rendery s herním LOD.
