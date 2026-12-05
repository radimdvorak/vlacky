# Stavební pomůcky

Experiment vychází z `main` na `135bcea`. Mřížka pomáhá kreslit pravoúhlé ulice a pravidelně stavět domy. Magnet nabízí umístění s vchodem ke komunikaci. Každá pomůcka začíná vypnutá a má vlastní stav po dobu běhu hry. Položení nebo přesun zapíše obvyklé souřadnice a natočení do společného světa pro mapu a 3D. Starší světy se načítají beze změny formátu.

## Ovládání

Dva pevné sloty vpravo nad spodní lištou, Magnet dole a Mřížka nad ním. Při výběru nástroje se zobrazí jen relevantní tlačítka. Přepnutí pomůcky zachová nástroj a nepatří do historie Zpět a Znovu. Při otevřené podnabídce mají její prvky přednost. V kině a 3D se pomůcky skryjí. Dotyk během pauzy nejprve obnoví hru podle stávajícího ovládání. Teprve další dotyk ovládá pomůcku.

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

Výsledky jednotlivých etap a reprodukci vizuální scény doplníme po ověření.
