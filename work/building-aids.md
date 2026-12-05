# Stavební pomůcky

Experiment vychází z `main` na `135bcea`. Mřížka pomáhá kreslit pravoúhlé ulice a pravidelně stavět domy. Magnet nabízí umístění s vchodem ke komunikaci. Každá pomůcka začíná při prvním spuštění vypnutá a její stav se ukládá v zařízení do `graphics.cfg` (`[building_aids]`) mezi spuštěními nezávisle na světě. Položení nebo přesun zapíše obvyklé souřadnice a natočení do společného světa pro mapu a 3D. Starší světy se načítají beze změny formátu.

## Ovládání

Mřížka a Magnet mají pevné pozice ve vodorovném panelu nad dvojicí Zpět a Znovu. Panel sleduje dvojici i v zalomené liště. Další pomůcka může rozšířit stejný řádek do šířky. Při výběru nástroje se zobrazí jen relevantní tlačítka. Přepnutí pomůcky zachová nástroj a nepatří do historie Zpět a Znovu. Při otevřené podnabídce mají její prvky přednost. V kině a 3D se pomůcky skryjí. Dotyk během pauzy nejprve obnoví hru podle stávajícího ovládání. Teprve další dotyk ovládá pomůcku.

| Nástroj | Mřížka | Magnet |
| --- | --- | --- |
| Silnice, lesní cesta, chodník | Ano | Později |
| Chalupa, městský dům, statek | Ano | Ano |
| Ruka při přesouvání domu | Později | Ano |
| Zahrada, hřiště, lampa | Později | Později |
| Koleje | Zvážit později | — |
| Stanice, zastávky, parkoviště, depo, čerpací stanice a molo | — | Stávající podmínky umístění |
| Krajina, voda, vegetace, vozidla, zvířata, postavičky a Ruka bez domu | — | — |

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
- Na Galaxy Tab A7 a Moto G73 změřit aktivní 2D stavění v hustém světě a srovnat se stejnou scénou s vypnutou pomůckou. Běžné měření 3D samo o sobě neověří odezvu tahu v mapě.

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

Náhled domu měl v této scéně podobný náklad ve všech měřených režimech. Pomalý je už volný tah silnice a mřížka mu přidává práci. Další krok je rozdělit cenu plánování, kontrol a vykreslení silničního náhledu na A7. Měření samostatného chodníku, dlouhého tahu, Moto G73 a pohodlí při hraní s dítětem zůstávají otevřené. Benchmarkový balíček zůstal na Galaxy Tab A7 nainstalovaný.

### Závěrečné ověření

- `tests/run.ps1 -Profile Play` prošel všemi 2 956 kontrolami. Závěrečný `tests/run.ps1 -Profile Full` prošel 5 408 kontrolami v 11 sadách na `5602839`. Automatizované scénáře pokrývají tlačítka a dotyk, geometrii a napojení, kolize, zrušení, přesun, Undo/Redo a kompatibilní uložení.
- Poslední nezávislé review oprav rozložení a mřížkových tahů nenašlo potvrzenou regresi P1 ani P2. V nejmenších neověřených oknech může tlačítko zmenšit nedostatek místa. Velmi dlouhý rozmáchlý tah stále přepočítává geometrický plán během každého pohybu.
