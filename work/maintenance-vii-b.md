# Maintenance VII-B – obnova přání postaviček

Na Galaxy Tab A7 klesl P95 z **59,2 na 46,8 ms** a snímků nad 50 ms ubylo ze **117 na 17** za přibližně 50 sekund. Cíle, přiřazování domovů a pravidla bublin při tom zůstala v provozu. [Souhrnná data A7 a PC](benchmarks/maintenance-vii-b-2026-12-12.json)

Základ je schválená diagnostika [VII-A](maintenance-vii-a.md) na `1999e29`. Tehdy v původní 3D scéně vyšel P95 57,0 ms. Při diagnostickém přeskočení celého těla `_refresh_wishes` klesl na 42,4 ms. VII-B obnovu přání zrychluje se zachovanou funkčností.

## Změny a složitost

1. **Dostupnost cílů.** Pro přání stačí druh cíle, pořadí a volné místo. Původní `_open_places` pro každou postavu vytvářel přes `play_spots` i souřadnice, obsazenost a dveře všech domů a záznamy pak filtroval. Nový dotaz vytváří jen seznam druhů. Obsazené sloty zahrad a hřišť se počítají jednou pro daný synchronní průchod. Dotaz zohledňuje, když je sama dotazovaná postava jediným držitelem slotu. Pořadí staveb před moly zůstává stejné.
2. **Domovy.** Vyhledání domu u dveří proběhne jednou na postavu a výsledek se předá stejnému vyhodnocení přání. Po zlevnění prvních dvou kroků zůstával tento průchod měřitelný, proto si nyní každá obnova sestaví seřazený seznam domů s plochami dveří. Kontrola používá původní přesný převod `to_local` a pořadí `_features`. Přidělování domovů probíhá dál v pořadí nákladu. Chování obnovy při přidání, obsazení nebo odebrání domu vychází z živého stavu dalšího průchodu.
3. **Seskupení bublin.** Pozice a odznaky se načítají jednou na aktivní postavu. Páry mimo maximální dosah 108 jednotek se odmítnou před tvorbou klíče a kontrolou hystereze. Párová smyčka zůstává (O(A²)) pro (A) aktivních bublin. Pořadí průchodu, volba nejbližšího a hranice vstupu/výstupu skupiny 86/108 zůstávají stejné. Velikost existujícího stavu hystereze se odvíjí od počtu blízkých párů.

Kontext obsazenosti a předpočítané pozice žijí jen po dobu obnovy. Každý průchod stále vyhodnocuje celý náklad světa. Výsledek `set_wish` a pravidla pro překreslení bubliny vychází ze stejných hodnot jako dřív.

## Rozpad CPU a škálování na PC

Krátké headless měření nad opakovaným deterministickým stavem `regular` s 48 postavami, 56 položkami nákladu, 24 stavbami, 12 domy a 13 vozidly. V této fixtuře jsou dostupné druhy `trip` a `bus`, bez hřišť, zahrad nebo aktivních lodí. Mediány pěti skupin po 20 voláních jsou v ms. Sloupce s fázemi jsou samostatné sondy a některé se překrývají, například domovní dotaz uvnitř vyhodnocení přání. Rozdílné časy fází s totožným kódem ukazují rozptyl PC, proto zisky jednotlivých sloupců nelze odečítat jako přesný rozpad ušetřeného času.

| Revize | Celá obnova | Vyhodnocení přání a domovní dotaz | Hledání domu u dveří | Párové seskupení bublin |
|---|---:|---:|---:|---:|
| `1999e29` základ | 6,70 | 4,80 | 0,85 | 2,14 |
| `382d974` cíle a sdílení výsledku pro postavu | 3,28 | 1,33 | 0,62 | 1,76 |
| `48cb9ad` také levnější páry | 2,14 | 1,40 | 0,64 | 0,68 |
| `ff4396c` také společný seznam domů a dveří | 1,37 | 0,75 | 0,18 | 0,55 |

Samotná iterace přes náklad vyšla na 0,005–0,008 ms. Opakované `set_wish` se stejnou hodnotou a velikostí bubliny na 0,01–0,02 ms. Na základu stály vlajky 0,015 ms, dostupné vlakové stanice 0,028 ms, autobusové zastávky 0,046 ms a kontrola lodí méně než 0,001 ms. Lodní část zde končí rychlou podmínkou kvůli nulovému počtu lodí. Rozpad nákladů při velkém počtu plujících lodí a při první invalidaci složité dopravní sítě zůstává otevřený.

Doplňková sonda Muse se 37 položkami nákladu a zahradami a hřištěm izolovala `_open_places` **2,46 → 0,30 ms**, `_home_is_free` 0,26 → 0,27 ms a seskupení bublin **0,97 → 0,28 ms**. Před finálním krokem snížil prototyp seznamu domů v témže procesu vstupní dotaz pro celý náklad z **0,52 na 0,10 ms**. Finální integrovaná varianta se sdíleným kontextem má v tabulce vlastní řádek.

### Skutečný počet postav ve světě

Při kontrolovaném přidávání postav zůstaly stavby a vozidla pevné. Tabulka ukazuje medián celé obnovy v ms. Počty zahrnují skutečně přidané položky a aktivní bubliny bez filtrace podle kamery. Výsledky při stovkách postav jsou syntetická zátěž.

| Postavy celkem | Aktivní bubliny | Blízké páry | Základ | Cíle | Cíle + páry | Finální včetně domů |
|---:|---:|---:|---:|---:|---:|---:|
| 48 | 46 | 206 | 6,13 | 3,18 | 2,21 | 1,40 |
| 96 | 94 | 210 | 16,43 | 9,71 | 4,16 | 2,50 |
| 192 | 190 | 276 | 48,60 | 32,75 | 8,67 | 5,12 |
| 392 | 390 | 446 | 135,32 | 146,82 | 19,46 | 11,77 |

U 392 postav dominuje porovnávání všech dvojic. Samotné zlevnění dostupných cílů tento případ spolehlivě nezlepšilo. Největší rozdíl v této škále přineslo odmítnutí vzdálených párů před vytvořením klíče.

### Paměť

Herní mezistav hystereze po průchodu obsahoval na obou koncích 206 párů v `regular` a 446 párů na 392 postavách. Za jeden průchod se dočasně drží pozice, odznak a index na aktivní postavu, seznam 12 domů v `regular` a nejvýš jedna položka obsazenosti na obsazený slot. V `regular` je mapa obsazenosti prázdná. Na PC ukázal `MEMORY_STATIC` po obnově rozdíl zhruba **+48 KiB** vůči základu, téměř stejný u 48 i 392 postav. Jde o celkovou statickou metriku procesu včetně načtených skriptů. Špičkové alokace uvnitř průchodu tato metrika nezachycuje a release APK statickou paměť nehlásí.

## Podmínky měření

Porovnání používá stejnou sondu `a7wish_live` na obou revizích. Záběr z VII-A obsahuje pět lidí a tři zvířátka, svět celkem 48 postav v 56 položkách nákladu. Oba běhy mají pevnou kameru, stejný 3D buffer, stejné nastavení stínů, vypnutou chůzovou animaci a obnovený počáteční stav dopravy. Po pěti sekundách zahřátí následuje 25 s měření, dvakrát na revizi. Sonda měří celkový čas funkce, nejdelší volání a časy snímků. Podrobné CPU sondy, záznam po snímcích a Perfetto jsou v tomto porovnání vypnuté. Proměřené verze používají Godot 4.7.2 a oddělený benchmarkový balíček.

Čas v `_refresh_wishes` za sekundu je `wish_total_ms / seconds`, kde `seconds` označuje měřené okno bez zahřátí. Pole `frames` ve walk sondě zahrnuje zahřátí, počet snímků ve statistice je `wish_frames + other_frames`. CPU rozklad na PC je samostatný a používá skutečný počet postav ve světě, tedy i postavy mimo výřez. Časy PC a A7 se přímo nesčítají.

V čistém A/B má referenční APK P95 59,0 a 59,3 ms. Historických 57,0 ms pochází z diagnostické série VII-A s jinou instrumentací. Pro výpočet přínosu používáme aktuální referenci se stejnou sondou jako u optimalizace. V nové referenci bylo za přibližně 50 s 117 snímků nad 50 ms a obnovou přání strávil tablet 51,0 ms každou sekundu. Teplota baterie byla 26,5 → 28,0 °C, termální stav 0. Ze záznamu byly ověřeny oba segmenty, 13 pohybujících se vozidel, počet postav a 3D rozměr 1280×768 v okně 2000×1200. Oprava PowerShell validátoru po uložení výsledků řešila startovací záznam bez pole `label`.

## Výsledky Galaxy Tab A7

Časy snímků a jednotlivých obnov jsou v ms. Počty snímků se sčítají přes dvě 25s okna. Sloupec ujeté vzdálenosti uvádí oba segmenty.

| Varianta | P50 | P95 | P99 | Průměr obnovy | Nejdelší obnova | Obnova ms/s | Nad 40 / 50 ms | Vozidla m |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Základ `1999e29` s měřicím režimem | 38,06 / 37,80 | 59,01 / 59,31 | 63,49 / 63,24 | 21,41 / 21,50 | 29,34 | 51,04 | 408 / 117 | 315 / 328 |
| Cíle + páry, bez sdílených dveří | 38,30 / 37,88 | 48,22 / 47,86 | 53,40 / 52,22 | 9,89 / 9,42 | 17,44 | 22,96 | 404 / 36 | 315 / 322 |
| Finální `ff4396c` | 38,39 / 37,94 | 46,66 / 46,89 | 50,39 / 51,23 | 7,83 / 7,78 | 9,66 | 18,57 | 439 / 17 | 315 / 327 |

Průměr segmentových P95 klesl o **12,38 ms (21 %)**. Na obnově přání se ušetřilo **32,48 ms práce za sekundu (64 %)**. Sdílený seznam domů přidal proti mezikroku dalších **1,26 ms P95** a ubral v průměru asi **1,85 ms z jednoho volání**. Finální P95 zůstává přibližně 4,4 ms nad diagnostickým odhadem 42,4 ms z VII-A. Cíl 40 ms se v této scéně neuzavřel a snímků těsně nad 40 ms naopak přibylo. Výsledkem je výrazně kratší chvost pravidelných záseků při téměř stejném mediánu.

Obě optimalizované varianty držely 8 postav v záběru a 0 animovaných postav v celém okně. Počty draw calls a primitiv odpovídají stejné scéně (mediány 419–426 a přibližně 484–497 tisíc). A7 ve všech třech měřeních začínala s baterií 26,5 °C a termálním stavem 0, končila na 27,5–28,0 °C se stavem 0. Vykázaná video paměť zůstala kolem 122 MiB. Character Art VI Integration byla při práci s A7 neaktivní. Benchmark byl po měření ponechán nainstalovaný.

## Funkční kontrola a review

- Regresní testy pokrývají pořadí a dostupnost zahrad, hřišť a skutečných mol, vlastní slot, dvojité obsazení, preview, živá volání bez kontextu, přesunuté a otočené domy i dva skutečně překrývající se vchody.
- Referenční algoritmus seskupování v testu ověřuje řetěz se stejným přáním, rozdílné odznaky, vodorovné i svislé bubliny, deterministickou volbu souseda, ostré hranice 86/108 a přechody mezi průchody.
- Nezávislé srovnání s `1999e29` na 11 shodných stavech zaznamenalo shodné výsledky přání, cílů, domovů, volby nejbližšího souseda a rozložení bublin. Scénář používá 60 postav a ověřuje také pohyb mimo záběr, přidání domu, Zpět, Znovu, odebrání postav, obnovení validního snapshotu, změnu silnic a reset.
- Implementaci připravil Muse Ember 1.1 Max. Nezávislé review Claude Sonnet 5.5 zkontrolovalo první snapshot `bebc89a` a finální produkční revizi `ff4396c`. Potvrzené mezery v testech a inicializaci kontextu jsou opravené. Poslední dva asserty na překryv dveří v `742a846` prošly v cíleném scénáři (36 kontrol).
- Finální `Full` na `742a846` dokončil všech 14 sad za 143 s s **10 992 kontrolami a nulou selhání**. Zahrnuje opětovnou kontrolu dopravy, výhledu, ukládání a obnovy. Pro testy i měření se používal pouze syntetický svět a oddělená testovací data.

## Opakování měření

Referenční APK sestav z `8e84084`, což je `1999e29` s měřicím režimem VII-B. Optimalizované APK sestav stejným příkazem z revize s ověřenou optimalizací. Sériové číslo musí patřit Galaxy Tab A7. Pro každý výstup nastav samostatnou cestu pod `%TEMP%\vlacky-*`.

```powershell
$device = '<sériové číslo Galaxy Tab A7>'
$apk = '<dočasná cesta k walk.apk>'
.\tools\android.ps1 -Release -WalkProbe -WalkMode a7wish_live -Output $apk
.\tools\character-walk-android.ps1 -WalkMode a7wish_live -Device $device -KeepInstalled -Apk $apk
```

Úplné lokální logy jsou v `%TEMP%\vlacky-vii-b-data`. Čistá sonda ukládá `results.json` do složky `vlacky-walk-probe-*` vypsané při spuštění. Těžší izolátor z VII-A (`a7wish`) zůstává použitelný pro rozpad pomalých snímků a porovnání s úplným přeskočením aktualizace.
