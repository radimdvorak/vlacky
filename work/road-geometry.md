# Společná geometrie silnic

Silnice se při načtení a po dokončené úpravě sjednotí v `scripts/road_geometry.gd`. Stejná uložená geometrie slouží 2D kresbě, 3D pohledu, dalšímu stavění i odvozené síti pro auta. Jednotlivé seznamy bodů zůstávají způsobem uložení větví; jejich počet není počet nezávislých sítí.

## Pravidla

- Napojení vloží doslova stejný bod do obou střednic. Přichycení konce upravuje geometrii, nevytváří neviditelnou vazbu v dopravě. Starší nepřesné konce se přichytí nejvýše o polovinu šířky vozovky (26 jednotek).
- Překrytý nebo obrácený tah se uloží jen jednou; zachová se jeho odlišné pokračování. Téměř shodné úseky mezi společnými kotvami lze sjednotit do vzdálenosti poloviny jízdního pruhu (13 jednotek).
- Dvě krátké odlišné větve mezi stejnými blízkými uzly tvoří skrytou smyčku: pokud jsou uzly vzdálené nejvýše 13 a obě větve dlouhé nejvýše 26, uzly se sjednotí. Stejně nasamplované kopie dlouhé silnice se takto nesmršťují.
- Hladce navazující konce se spojí do jednoho tahu. Výrazné odbočky, velké okruhy a oddělené paralelní silnice zůstávají zachované.
- Přesnost souřadnic je 0,001 jednotky. `road_network.gd` používá pouze tuto numerickou přesnost, nikoli původní toleranci jednoho bodu pro přemostění mezery.
- Konce s autobusovou točnou jsou chráněné před přichycením k okolní cestě.

Normalizace je opakovatelná a výsledek se ukládá běžným ukládáním hry. Nevzniká zvláštní migrační soubor ani nový opravovací režim. Běžná ochrana ukládání se nemění.

## Vozidla a stavby

Při slučování se polohy převádějí podle původní střednice a směru jízdy. Probíhající oblouk auta zůstává zachovaný a převede se jeho výjezd. Skutečně smazaná vozovka nadále odpojí auto na místě; sjednocení ji nesmí zaměnit za přichycení k jiné silnici. Zastávky a točny obnoví vazbu podle své polohy.

Po načtení se změna geometrie označí k automatickému uložení. Další načtení už uložené cesty znovu neposouvá.

## Ověření na PC

Regrese v `road_geometry_checks.gd`, `advanced_play` a `world_store` pokrývají přesné kotvy, skutečné odmítnutí mezery v samotném dopravním grafu, překryvy, husté kopie tahu, dlouhou řadu spojů, zachování velkého okruhu a paralelních cest, převod vozidel, zastávku, točnu a automatické uložení po načtení.

Celý profil `Full` prošel 2 516 kontrolami bez selhání. Obsahuje také kontrolu zachování probíhajícího odbočení při sjednocení okolní cesty a odstavení auta na místě po smazání jeho výjezdu.

Na kopii hráčského světa se šest původních tahů sjednotilo na čtyři s deseti hranami dopravní sítě. Po další normalizaci se geometrie neměnila; 3D dostalo stejné cesty jako 2D. Skutečné rendery obou pohledů a diagnostické výstupy jsou v systémovém temp.

V původní reprodukci záseku se po převodu obě auta rozjela. Za 30 sekund pevné simulace ujela přibližně 2 090 a 2 178 herních jednotek; nejmenší měřená vzdálenost kolizních kapslí byla 20,94 při požadovaných 19. To je kontrola funkce a odstupu, nikoli měření plynulosti.

Jednorázová normalizace tohoto staršího světa na PC trvala přibližně 71 ms, kontrolní průchod sjednocené geometrie 22 ms. Za běžného hraní je výsledek uložený v cache a přepočítává se při změně cest. Čas dokončení stavění na telefonu a A7 zbývá ověřit; PC čísla nejsou měřením tabletu.
