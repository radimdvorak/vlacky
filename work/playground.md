# Hřiště se dvěma věžičkami

Vybraný návrh 2: dvě nízké dřevěné věže s modrými střechami, krátká lávka, skluzavka, jedna houpačka, malý kolotoč, lavička a dva stromy.

## Současné chování

- Stavby → Hřiště, návrat do Ruky po položení. Náhled a odmítnutí kolizí s tratí, vozovkou, vodou a stavbami; půdorys se natočí s hřištěm.
- Cestujícího lze přenést na věž, lávku, začátek skluzavky, sedátko houpačky nebo na jedno ze tří sedadel kolotoče. Jeden cestující na každém místě, bez povinných úkolů.
- Sklouznutí trvá přibližně 2,8 s. Postavička pak zůstává dole a lze ji kdykoliv vyzvednout. Houpačka se rozkývá ťuknutím nebo tahem za horní příčku a postupně utichá. Pauza zastaví oba pohyby.
- Kolotoč se roztočí ťuknutím na plošinu nebo tažením po ní; po puštění pokračuje pomalu a zastaví se. Rychlost při tahu odpovídá pohybu ruky, nejvýše 2,5 rad/s. Na sedadle dítě sedí a jede s kolotočem; usednutí ho také trochu roztočí. Jeho poloha se ukládá s ostatním hřištěm.
- Při oddálení vyhrává bližší cíl: ťuknutí na příčku nerozebere postavičku ze sedátka jen kvůli její zvětšené oblasti pro uchopení; dotyk přímo na postavičce ji dál zvedne.
- Přesun a otočení zachovávají cestující. Smazání hřiště je ponechá na zemi; historie vrátí stavbu, postavičky i jejich místa. Zrušené přenášení postavičku vrátí do původního místa.
- Snímek světa verze 28 ukládá místo a průběh sklouznutí i výchylku/rychlost houpačky. Od tohoto kroku také polohu kolotoče. Starší světy migrují bez změny jejich obsahu.

## Oba pohledy a náročnost

`scripts/playground_art.gd` sdílí půdorys, pevné díly a 3D souřadnice herních míst. 2D promítá výšku do mapy, 3D používá skutečnou výšku z `WorldState.PayloadPose.height`. Souřadnice skluzavky i houpačky jsou pro oba pohledy stejné.

| Prvek | Období | 3D vykreslování |
| --- | --- | --- |
| Věže, lávka, schody, lavička | Zimní bílé střechy a horní plochy ve 2D i 3D | Pevné části sloučené do jednoho modelu, následně do regionálních dávek; bez vlastního LOD |
| Dva stromy | Jaro, léto, podzim a zimní sníh; společná paleta | `_broadleaf` → `_foliage` → sdílené `model_lod.add_grove`, tři LOD |
| Drobné sloupky lávky | Barvy a zimní horní madla | Oddělená sloučená síť s `distance_detail` |
| Houpačka | Zimní příčka; sedátko zůstává barevné | Jedna animovaná síť, bez přestavby okolí |
| Kolotoč | Plošina, stožár a baldachón ve všech obdobích; v zimě zasněžené | Plošina a stožár ve společné síti, sedadlo jako vlastní animovaná síť; bez přestavby okolí |
| Cestující | Stávající postavičky | Stávající sdílené modely; vlastní LOD postav se tímto krokem nepřidává |

Živá výchylka ani otáčení kolotoče není v podpisu statické geometrie. Při prázdném hřišti bez pohybu se jeho `_process` vypne. Všechny čtyři sezony jsou prohlédnuté na skutečných renderech obou pohledů, včetně postaviček na vyvýšených místech.

## Kolotoč a reakce na dotyk, 18. 11. 2026

Regresní `Full` prošel (2715 kontrol), z toho `advanced_play` 1456 a `view` 335. Nové kontroly: v `tests/playground_checks.gd` kolotoč (ťuknutí, tah bez skoku, pomalé zastavení, jízda cestujícího, uložení polohy a záporného úhlu), v `tests/house_door_checks.gd` reakce postavičky na dotyk (vždy jiná, končí sama, figurka usne), střídání přání a domovský dům postavičky (včetně toho, že po jeho zrušení přání zmizí a po Undo se vrátí), v `tests/playground_view_checks.gd` otáčení kolotoče ve 3D, vstup postavičky do vlastního domku a uvolnění sedadla kolotoče.

Bublinka v 3D nese obrázek stejně jako v mapě: domeček, květinu nebo skluzavku na bledém balonku. Postavička si pamatuje svůj dům (jakmile stojí před domkem, je to její domov) a přání „domů“ ukazuje právě ten; v 3D je to i cíl, do kterého se dá postavička poslat.

Kolotoč stojí uprostřed hřiště mezi skluzavkou a schody: plošina o průměru 48, stožár vysoký 50 a baldachón 26; jedno sedadlo 18 od středu se otáčí s plošinou. Jedno sedadlo, ne víc: na tři by se portréty dětí v hřišti překrývaly. V 2D je plošina kruh, v 3D válec; rozměr sedadla a jeho barva jsou sdílené mezi oba pohledy. Řemeslník v zimě dostane sníh na plošině, stožáru i baldachónu.

Rendery všech čtyř období v 2D i 3D jsou v systémovém temp: `vlacky-playground-renders`. Výkon na tabletu ani telefonu zatím neměřen.

### Měřítko vůči okolní krajině

Jednotlivé prvky mají vlastní menší rozměry, bez škálování celé stavby či cestujících. Lavička přebírá rozměry sedáku autobusové zastávky; venkovní opěradlo zůstává samostatným doplňkem. Stromy ve 2D používají společnou kresbu lesního listnáče (`LandscapeArt.draw_tree`), ve 3D běžnou výšku a šířku koruny; odstín už nezpůsobuje zvětšení hřištních stromů.

| Prvek | Před úpravou | Současné provedení |
| --- | --- | --- |
| Vrchol věže, 3D | 3,4 | 1,88; chalupa s komínem má 1,87 |
| Plošina / začátek skluzavky | 1,2 | 0,6 |
| Šířka horní příčky houpačky | 1,84 | 1,22; tělo chalupy má 1,3 |
| Nejvyšší bod houpačky | 2,37 | 1,57 |
| Sedák lavičky, délka × hloubka × tloušťka | 1,36 × 0,4 × 0,12 | 0,86 × 0,16 × 0,08, shodně se zastávkou; výška středu 0,4 |
| Parametry listnáče, šířka koruny / výška | 1,12 / 1,55 | 0,68 / 1,2; běžný les používá rozsahy 0,55–0,78 / 0,9–1,5 |
| Vyhrazený půdorys, světové jednotky | 455 × 275 | 360 × 225, asi o 35 % menší plocha |

Věže, lávka, schodiště, dráha sklouznutí, sedátko i délka závěsů houpačky sdílejí nové souřadnice mezi oběma pohledy. Herní místa uložených postaviček se při načtení počítají z nového tvaru; velikost postaviček, vyzvedávání a ovládání podle vzdálenosti dotyku zůstávají zachované. Regresní scénář kontroluje překrývání nezmenšených portrétů po 15° otočení, včetně různých fází skluzu a obou krajních výchylek houpačky.

Nové rozměry byly prohlédnuté na PC vedle domků, běžného lesa a zastávky, v obou pohledech ve všech sezonách. Následovalo telefonní ověření menšího provedení popsané níže; pohodlí a objevitelnost ovládání ještě posoudí dítě.

PC kontroly zmenšené verze: prošly sady `advanced_play`, `world_store` a `view`; také nová regrese nezmenšených portrétů ve všech natočeních a mezních polohách. Nové skutečné snímky jsou v temp jako `vlacky-playground-small-2d.png` a `vlacky-playground-small-3d.png` (stejné okolní domky, les a zastávka), sezony v `vlacky-playground-small-seasons/` včetně společného přehledu `playground-small-seasons.png`.

## Telefonní ověření menšího hřiště, 15. 11. 2026

Moto G73 5G přes bezdrátové ADB/Tailscale. Nově sestavené APK aktualizovalo stávající `cz.vlacky.hra.benchmark` s `-KeepInstalled`; aplikace zůstává nainstalovaná a testovací svět na konci pozastavený. Běžná hra ani její uložený svět se neměnily.

Profil `gameplay_playground`, fixture `regular`: 9 tratí, 3 vlaky a 10 silničních vozidel. Šest variant se stejným snímkem světa a kamerou, 3D viewport 2000 × 900, snímky displeje 2400 × 1080; léto a jasno, zapnuté stíny a vypnutá dynamická pojistka rozlišení. **Skutečný provoz SceneTree, nikoli pevný krok:** každý měřený interval trval přibližně 12 s po dvousekundové přípravě. Vozidla byla explicitně rozjetá; auta ujela souhrnně 6 460–6 475 a vlaky přibližně 1 550 světových jednotek v každé variantě. Přidané houpačky se houpaly s cestujícími, další postavičky se sklouzly bez umělého opakování.

| Pohled | Hřiště | Průměr snímku ms | P95 ms | Maximum ms |
| --- | ---: | ---: | ---: | ---: |
| 2D | 0 | 16,88 | 21,43 | 48,76 |
| 2D | 1 | 16,72 | 18,93 | 46,47 |
| 2D | 6 | 21,18 | 23,35 | 57,76 |
| 3D | 0 | 20,31 | 23,90 | 38,23 |
| 3D | 1 | 20,35 | 25,69 | 36,34 |
| 3D | 6 | 24,27 | 26,13 | 55,38 |

Všechny krátké varianty splnily telefonní limit P95 ≤ 33,3 ms. Šest hřišť zvýšilo průměr 3D zhruba o 4 ms; jednotlivé snímky až 55,38 ms znamenají občasné zadrhnutí i při splněném P95. Při přípravě byly snímky 0,56–0,73 s, mimo měřený interval, také ve variantách bez hřišť. Jde o jeden krátký porovnávací běh, nikoli měření dlouhodobého zahřátí. Konečný údaj baterie byl 52 % a 26 °C, telefon se nenabíjel; nejde o měření spotřeby.

Přes skutečné dotykové události ADB na telefonu bylo při oddáleném pohledu ověřeno:

- Otevření nabídky Staveb a položení menšího hřiště.
- Přenesení cestujícího ze stanice na začátek skluzavky, průběh sklouznutí a vyzvednutí dole.
- Usazení na houpačku a tah přímo za střed horní příčky: cestující zůstal na sedátku a snímky zachytily různé fáze houpání.
- Přímé vyzvednutí ze sedátka na lávku a umístění druhého cestujícího na sousední věž.
- Přesun hřiště s oběma cestujícími, otočení s cestujícím a vrácení otočení přes Zpět; postavička zůstala vzpřímená na správném místě.

Prohlédnuty byly skutečné telefonní snímky 2D i 3D. Log po měření a dotykových zkouškách neobsahoval `SCRIPT ERROR`, `ERROR:`, výjimku ani pád. Nebyla potřeba další úprava kódu. Ověření přesnými dotykovými souřadnicemi nenahrazuje posouzení pohodlí a objevitelnosti ovládání dítětem. Zbývá tablet A7, delší hraní, zátěžový svět, zima/počasí, paměť a restart s uloženým rozběhnutým sklouznutím.

Artefakty v systémovém temp: `vlacky-tablet-3d-64ea8ecb43ce4385adf67ec2e9592ae9/` (`view3d.apk`, `results.json`, log a šest telefonních snímků). Dotykové snímky mají prefix `vlacky-small-`: `slide.png`, `seated.png`, `swing.png`, `swing-later.png`, `tower.png`, `moved.png`, `rotation.png` a `final-phone.png`. Po úklidu temp je nutné je vytvořit znovu.

## Telefonní ověření před zmenšením, 14. 11. 2026

Následující čísla a dotykové zkoušky patří původnímu většímu provedení. Nejsou výsledkem měření aktuálně zmenšeného hřiště; nový běh je uveden výše.

Moto G73 5G, připojený přes ADB/Tailscale. Jen izolovaná aplikace `cz.vlacky.hra.benchmark`, aktualizace přes stávající instalaci a `-KeepInstalled`; běžná hra a její svět se neměnily. Benchmark zůstává nainstalovaný.

Profil `gameplay_playground`, fixture `regular`: 9 tratí, 3 vlaky a 10 silničních vozidel. Pro každý ze šesti případů nový svět ze stejného snímku, stejný kamerový pohled i rozlišení, za jasna v létě, vypnutá dynamická pojistka rozlišení a zapnuté stíny. App/3D viewport 2000 × 900, snímky displeje 2400 × 1080. Přidaná plocha má ve všech variantách stejné hranice. První příprava je mimo měřený interval.

**Časování je skutečný provoz**, běžné zpracování SceneTree, nikoliv pevný krok 1/60 s na vykreslený snímek. Každý interval trvá přibližně 12 s; obnovená vozidla se explicitně rozjedou a běh vyžaduje nenulovou ujetou vzdálenost. V každém intervalu silniční vozidla ujela souhrnně 6 451–6 474 a vlaky přibližně 1 550 světových jednotek. Při přidání jsou obsazené houpačky rozkývané a cestující se sklouznou; po dojezdu zůstávají dole, nejsou uměle opakovaně teleportováni na start.

| Pohled | Hřiště | Průměr snímku ms | P95 ms | Maximum ms |
| --- | ---: | ---: | ---: | ---: |
| 2D | 0 | 16,64 | 19,30 | 43,72 |
| 2D | 1 | 16,71 | 19,52 | 53,27 |
| 2D | 6 | 18,86 | 20,51 | 50,02 |
| 3D | 0 | 20,19 | 24,60 | 35,36 |
| 3D | 1 | 20,47 | 24,84 | 39,13 |
| 3D | 6 | 23,29 | 24,78 | 52,13 |

V těchto krátkých případech telefon splnil P95 ≤ 33,3 ms s rezervou. Šest hřišť zvýšilo průměr 3D zhruba o 3,1 ms; podobné P95 neznamená nulovou cenu. Maximum 52,13 ms přesahuje limit jednotlivého snímku, P95 ho nezaručuje. Během přípravy byly zaznamenány i snímky 0,56–0,77 s, mimo měřený provoz a také bez hřišť.

Na stejném telefonu bylo přes skutečný dotykový vstup ověřeno otevření nabídky Staveb, položení hřiště, přesun cestujícího ze zastávky na skluzavku, jeho pohyb po skluzavce, přenesení dole na houpačku a rozhoupání tahem za příčku. Skutečné snímky 2D a 3D byly prohlédnuty. Opětovné načtení uloženého hřiště a zrušení přenášení jsou ověřeny testy na PC; po dodatečných opravách těchto cest se telefonní porovnání vykreslování neopakovalo.

Dotyková zkouška při oddálení odhalila překrytí oblasti cestujícího a příčky. Po opravě výběru bližšího cíle je tato regrese pokrytá vstupním scénářem při zoomu 50 %. Opravené `view3d-final.apk` znovu aktualizovalo stávající benchmark; stejný přesun a tah přímo za střed příčky byl zopakován na telefonu. Dva skutečné snímky ukazují cestujícího na sedátku v různých fázích houpání, bez vyložení na zem. Tato oprava mění jen výběr při dotyku, nikoliv kresbu či průběžnou simulaci měřeného A/B.

### Pokrytí a zbývající ověření

- Regresní `Full` prošel; po opravách načtení a zrušení tahu znovu prošly dotčené sady `advanced_play` a `world_store`. `view` zahrnuje sezonní modely, sdílené stromové LOD, zachování animované houpačky při slučování, výšku postaviček a neměnný podpis geometrie za pohybu.
- Test ukládání zapisuje a znovu načítá vlastní dočasný `playground.json`, nikdy skutečný `user://world.json`.
- Pro další běh: `tools/experiment-3d-android.ps1 -Device <adresa:port> -KeepInstalled -Fixture regular -Profile gameplay_playground -TimeoutSeconds 300`. Opakování bez instalace: doplnit přesně předchozí `-Apk` a `-ReuseInstalled`.
- Zbývá A7, zátěžový svět, delší hraní, zahřátí, zima/počasí, samostatné měření paměti a posouzení ovládání dítětem. Paměťový údaj není v krátkém logovém přenosu tohoto běhu dostupný; neveřejný soubor vydaného benchmarku nebyl přes ADB čitelný.

Artefakty tohoto běhu jsou v systémovém temp: `vlacky-tablet-3d-bd99456fe1374f4380866a9c70358b9a/` (`results.json`, log, šest snímků, měřené APK a opravené `view3d-final.apk`), `vlacky-playground-seasons/` (osm sezonních renderů a dva přehledy), `vlacky-playground-slide-phone.png` (sklouznutí) a `vlacky-playground-seated-final-phone.png`, `vlacky-playground-swing-final-phone.png` / `vlacky-playground-swing-later-phone.png` (opravené dotykové hraní). Po úklidu temp je nutné je vytvořit znovu.
