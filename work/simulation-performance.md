# Výkon společné simulace

2026-11-09, PC (Windows, Godot 4.7.2, headless). Měří `tools/simulation_probe.ps1`: deterministický pevný krok 1/60 s, engine spuštěný s `--fixed-fps 60`, 600 kroků. Zátěžový svět: 5 vlaků, 32 silničních vozidel, 12 přejezdů, 4 výhybky; běžný: 3 vlaky, 10 vozidel. Svět staví `tools/simulation_fixture.gd`, stejný jako 3D benchmark na tabletu.

Čísla jsou čas simulace na PC, ne FPS ani výsledek z tabletu. Dřívější měření na tabletu ukázalo přibližně 5–6× delší krok než PC.

## Výsledky

**Aktuální doplnění 2026-11-10 — mřížka aut:** v samostatných 600krokových PC bězích klesla silniční část zátěže z 1,55 na 1,47 ms/krok (celá simulace 2,38 → 2,31 ms). Běžný svět s deseti vozidly dál používá přímou kontrolu, 0,42 ms silničního provozu. Jde o malé zlepšení v jednotlivých bězích, nikoli FPS či měření tabletu. Uložené polohy a jejich otisky se shodují (odchylka 0,000), žádné překryvy či zaseknutá auta; hrubší krok 4/60 s také prošel bez překryvů a zaseknutí. [Souhrny a otisky](benchmarks/traffic-grid.json).

Mřížka je platná jen uvnitř podkroku a aktualizuje se po pohybu každého auta; přenášení a pokládání používá živé polohy. Odbočující auta zůstávají v každém dotazu kvůli rezervaci celé jejich budoucí dráhy. Přesné kontroly tvaru auta i autobusů se nemění.

| Stav | Zátěž ms/krok | Běžný ms/krok | Hledání po celé křivce / krok | Průchody kolejí / krok |
| --- | --- | --- | --- | --- |
| Výchozí (`ef63ac9`) | 11,8 | 3,0 | 912 | 594 |
| Sdílené polohy souprav | 8,9 | 2,3 | 912 | 31 |
| Přeskočení vzdálených přejezdů, sdílený stav přejezdů | 4,3 | 1,3 | 111 | 31 |
| Předběžné vzdálenostní meze ve smyčkách provozu | 2,7 | 0,94 | 111 | 31 |
| Bloky přejezdů jen v dosahu tohoto kroku | 2,3 | 0,70 | 111 | 31 |

Po každém kroku se polohy všech vozidel v obou světech shodovaly s výchozím během (největší odchylka 0,000). Úplná sada 1 937 kontrol prošla.

## Příčiny a úpravy

- **Opakované polohy vagonů.** Přejezdy, mosty, silniční provoz i pohledy počítaly polohu každého vagonu znovu průchodem kolejového grafu a každý průchod prohledával všechny výhybky. Souprava nyní polohy a trasu před sebou (250 jednotek) spočítá jednou za stav a snímek. Přepnutí výhybky nebo obnova sítě mezipaměť zneplatní.
- **Hledání nejbližšího bodu na celé silnici.** `Curve2D.get_closest_offset` prochází všechny body křivky, přitom se volalo i pro auta daleko od přejezdu. Napojení přejezdu si při úpravě silnic pamatuje dosah a polohu, blok přejezdů svůj obdélník. Vzdálené body se vyloučí bez hledání; tento filtr nemění výsledek.
- **Stejný dotaz pro každý vlak.** Obsazení přejezdů auty se počítá jednou pro všechny vlaky, dokud se auto nepohne. Uzavření přejezdu se počítá jednou za podkrok provozu, poloha výjezdu z bloku jednou za úpravu silnic.
- **Volání funkcí pro vzdálené objekty.** V GDScriptu stojí samotné volání funkce víc než porovnání vzdálenosti. Přejezd si pamatuje poloměr, za kterým žádné jeho napojení nemůže auto zasáhnout, a kontrola mezer mezi auty nejdřív porovná horní mez pro nejdelší vozidlo. Výsledky zůstávají shodné.
- **Spirála zpomalení.** Pomalý snímek dříve naplánoval až 15 podkroků provozu, a další snímek byl ještě pomalejší. Snímek řízený enginem nyní dožene nejvýše 4/60 s. Pod 15 FPS se auta mírně zpomalí místo dalšího trhání.

## Oprava měření celého světa

Kamera hry se kotví v levém horním rohu. Dřívější případy „celý svět v záběru“ proto ukazovaly jen jeho čtvrtinu a závěr, že 2D kresba stojí ~11 ms, platil jen pro ni. Sondy nyní celý svět skutečně zobrazí (`4dfc6c7`). Skutečná hra na tabletu:

| Svět | FPS | P95 ms | Aktualizace ms | Kreslení ms | Kreslicí volání |
| --- | ---: | ---: | ---: | ---: | ---: |
| Běžný, celý svět | 37,2 | 28,2 | 7,9 | 19,0 | 1 330 |
| Běžný, vesnice při 100 % | 50,8 | 20,4 | 7,9 | 11,8 | 645 |
| Zátěž, celý svět | 22,9 | 49,7 | 25,1 | 18,6 | 1 340 |
| Zátěž, vesnice při 100 % | 37,9 | 31,1 | 14,7 | 11,7 | 646 |

Při oddálení na celý svět rozhoduje počet kreslicích příkazů. Godot je ve 2D neslučuje, pokud se střídají druhy (čáry, kruhy, vyhlazené pásy): výhybka stojí ~30 volání, stanice 31–39, tunel ~40, domek 15–24, auto ~11, silnice 120, koleje ~97. Statické vrstvy tvoří jen 17 % volání, předkreslení do dlaždic by proto nestačilo; pomohlo by kreslit každý objekt jedním příkazem (trojúhelníky s barvou ve vrcholech, případně předkreslená textura objektu).

## Jeden kreslicí příkaz na objekt

`scripts/batch_canvas.gd` přijímá stejné příkazy `draw_*` jako uzel, převede je na trojúhelníky s barvou ve vrcholech a vykreslí je jedním příkazem. Vyhlazené hrany nahrazuje jednotkovým průhledným okrajem, který leží napůl uvnitř tahu, takže šířka čar zůstává stejná. Text, textury a neobvyklé rámečky předá uzlu v původním pořadí. Používají ho domky, stanice, zastávky, postavy, závory, mosty, tunely, výhybky, koleje, křížení kolejí, potoky a silnice.

Zátěžový svět celý v záběru na PC: 1 574 → 449 kreslicích volání (statické vrstvy 266 → 13, tunely 162 → 10, domky 15–24 → 1–2). Zbývá hlavně lišta nástrojů (112). Snímky celku, stanice, tunelu, výhybky, přejezdu, domků a mostu jsou shodné s původní kresbou. Měření na tabletu čeká na připojení.

## Profil snímku na tabletu

Odčítací rozpis (`breakdown` v 3D benchmarku): každý případ vypne zpracování všech uzlů jednoho skriptu a měří pokles času aktualizace. Běžný svět: aktualizace 11,6 ms, z toho silniční provoz 8,3 ms, vlaky 2,9 ms, stavby 2,0 ms, kouř 0,9 ms; zbytek do 1 ms. Zátěž: aktualizace 46,5 ms, z toho silniční provoz 40,4 ms a vlaky 2,8 ms. Kreslení 2D stojí v obou světech dalších ~20 ms.

## Pomalé snímky

Silniční provoz se dosud vždy dělil na kroky po 1/60 s, takže snímek 1/15 s spočítal všechna pravidla čtyřikrát. Při 60 FPS zůstává krok i dráhy beze změny. Delší snímek nyní používá kroky 1/30 s: při 30 FPS jeden výpočet místo dvou, v zátěži dva místo čtyř. Sonda (`-Frame 2`, `-Frame 4`) za 30 simulovaných sekund nenašla žádný překryv ani zaseknutí aut a ujetá vzdálenost se liší o méně než 3 %; sonda nyní při překryvu nebo zaseknutí selže.

## Skutečná hra na tabletu

`tools/performance_android.ps1` nově měří stejné větší světy přímo v běžné hře (2D, provoz v reálném čase, `main` `593488a`):

| Svět | FPS | P95 ms | Aktualizace ms | Kreslení ms | Kreslicí volání |
| --- | ---: | ---: | ---: | ---: | ---: |
| Běžný, celý svět v záběru | 45,1 | 24,3 | 11,4 | 10,8 | 560 |
| Běžný, přiblížený | 47,3 | 21,9 | 9,3 | 11,8 | 646 |
| Zátěž, celý svět v záběru | 25,1 | 46,6 | 29,0 | 10,9 | 569 |
| Zátěž, přiblížený | 25,5 | 45,7 | 27,6 | 11,7 | 655 |

Po delších krocích při pomalém snímku a omezení bloků přejezdů na dosah kroku (`64ed034`):

| Svět | FPS | P95 ms | Aktualizace ms | Kreslení ms |
| --- | ---: | ---: | ---: | ---: |
| Běžný, celý svět v záběru | 48,0 | 21,7 | 10,0 | 10,8 |
| Běžný, přiblížený | 50,5 | 22,0 | 8,0 | 11,8 |
| Zátěž, celý svět v záběru | 30,4 | 41,8 | 22,0 | 10,9 |
| Zátěž, přiblížený | 34,6 | 35,7 | 17,1 | 11,8 |

Tato tabulka ukazovala jen čtvrtinu světa (viz oprava výše).

## Kresba 2D

`tools/draw_probe.gd` rozkládá kresbu stejného světa podle vrstev. Silnice a koleje kreslily vyhlazené pásy přes všechny vypečené body (po 4 jednotkách) a sloupky mostů jako 32úhelníky. Po zjednodušení obrysů (odchylka do čtvrt jednotky) a přizpůsobení kruhů klesl počet trojúhelníků v zátěžovém světě z 95 676 na 51 264 při shodném obrazu. Domky navíc spouštěly svou kresbu každý snímek a přejezdy se překreslovaly i v klidu.

Na tabletu se 2D kresba velkého světa nezrychlila (stále ~20 ms): rozhoduje počet kreslicích příkazů, které Godot v 2D neslučuje (~1 350 volání na snímek). Odstranění zbytečného překreslování snížilo čas aktualizace.

## Tablet

Samsung Galaxy Tab A7, skutečné časování hry, 3D experiment nad tímto `main` (`3561228`):

| Svět | 2D | 3D nadhled | Kabina vlaku | Auto | Autobus |
| --- | ---: | ---: | ---: | ---: | ---: |
| Běžný (3 vlaky, 10 vozidel), dříve 12,6 / 14,7 / 16,5 / 15,2 FPS | 29,8 | 30,5 | 44,7 | 36,2 | 40,4 |
| Zátěž (5 vlaků, 32 vozidel), dříve 3,2 FPS | 14,2 | 14,6 | 16,1 | 14,8 | 15,4 |

## Zbývá

Na tabletu se zátěžový svět při pomalém snímku počítá ve čtyřech podkrocích, takže čas podkroku se násobí. Zbylý čas provozu tvoří kontroly mezer a přejezdů při každém pohybu auta. Dalším krokem je přeměření na tabletu ve 2D i 3D. Teprve podle něj případně přidat mřížku okolí pro kontrolu mezer; nativní jádro zvažovat až potom a jen pro tuto úlohu.
