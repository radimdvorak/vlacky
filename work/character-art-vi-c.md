# Character Art VI-C – animace zvířátek

Uživatel výtvarně schválil animace všech pěti dřevěných zvířátek na `670f175`. Mírná mechanická strnulost patří ke stylu. Preferovanou technikou je vertex shader, dlouhodobým kompatibilním fallbackem pevné části a poslední bezpečnou možností statický model. LOD 2 zůstává statický a výchozí konfigurace vypnutá.

## Výtvarný záměr

Dílky se hýbou v malém rozsahu kolem místa, kde se stýkají s tělem. Schválené barvy, proporce a povrchy vycházejí ze stejných modelů jako u statické varianty. Měřítko záběrů sahá od detailu s kontaktem tlapek po nadhled z běžné hrací vzdálenosti.

| Druh | Vertex shader | Pevné části | Meshů při kroku s pevnými částmi |
|---|---|---|---:|
| Králíček | Původní odskok, drobný pohyb předních tlapek a oušek | Původní odskok a přední tlapky | 3 |
| Kočička | Střídání všech tlapek a pohyb ocásku | Tlapky a ocásek | 6 |
| Pejsek | Střídání úhlopříčných dvojic tlapek a vrtění ocáskem | Tlapky a ocásek | 6 |
| Želvička | Pomalejší střídání tlapek a drobný pohyb hlavičky, pevný krunýř | Tlapky a pevný krunýř | 5 |
| Srnka | Lehká chůze a pohyb hlavičky i oušek | Tlapky | 5 |

`RenderOptions.animal_walk_request` přijímá `off`, `auto`, `shader` nebo `rigid`. Shader v animovaném LOD 0/1 používá jediný mesh a neprůhledný materiál s fragmentem ověřeným na človíčcích. Pevné části vycházejí ze stejných šablon. Sdílené díly v cache zůstanou dostupné, dokud je používá živá instance. LOD 2 a ustálená zvířátka mají jediný statický mesh. Shader i pevné části sdílejí s človíčky stav, fázi z ujeté vzdálenosti, volbu techniky a jediný strop 32 instancí na pohled. Velikost společného rozpočtu pro budoucí produkční konfiguraci patří do integrace.

Korekce výšky se u kočky, psa, želvy a srnky řídí skutečně vykreslenou silou animace. Původní odskok králíka, výskok po dotyku a výšky podpor mají svůj původní průběh. Render používá vzdálenost ze stávajícího DTO. Simulace, ukládací formát, 2D kresba a kamery používají stejné vstupy jako před experimentem.

## Ukázky na PC

Videa zachycují skutečný 3D pohled Godotu s aktivní volbou LOD. Zvířátka jdou po zadané trase stejnou rychlostí jako v běžné chůzi. V každém záběru stojí, rozcházejí se a znovu zastavují. Ukázky jsou bez zvuku. Ve srovnání běží vlevo vertex shader a vpravo animace pevných částí.

## Metodika měření

Godot 4.7.2, renderer Compatibility (OpenGL 3.3), i7-13700H, GeForce RTX 4060 Laptop GPU. Výřez 864 × 540 s MSAA 2×, VSync vypnutý. Stejná vesnice, kamery a předem stanovené polohy zvířátek ve všech technikách. Lokální měření používá existující trasové tweeny, posunuté o pevný kousek před každým snímkem, aby vzorky jednotlivých režimů odpovídaly stejným pozicím. Celkový čas snímku je měřený z reálného času mezi snímky. Běh zahrnuje reálné vykreslení a 3D synchronizaci s LOD. Vozidla v měřicí scéně stojí. Měření je určeno pro porovnání technik na PC.

Každý počet má dvě měřené série v pořadí statika, shader, pevné části, pevné části, shader, statika. Po 35 zahřívacích snímcích následuje 150 vzorků. Časy P95 uvádějí rozmezí mezi dvěma opakováními. Počet volání kresby a trojúhelníků je medián pro viditelnou část celého 3D viewportu, včetně vesnice.

## Výsledky na PC

| Zvířátka | Varianta | Zaplněné sloty | P95 snímku (ms) | P95 synchronizace a LOD (ms) | Draw calls ve viewportu | Draw calls celého snímku | Trojúhelníky ve viewportu |
|---:|---|---:|---:|---:|---:|---:|---:|
| 5 | Statika | 0 | 2,73–3,41 | 0,77–1,05 | 333 | 448–450 | 77 283 |
| 5 | Shader | 4 | 2,91–4,33 | 0,96–1,35 | 332–333 | 449 | 77 281–77 283 |
| 5 | Pevné části | 4 | 3,39–3,83 | 1,24–1,39 | 413 | 530 | 77 283 |
| 20 | Statika | 0 | 3,61–4,54 | 1,26–1,50 | 408 | 523 | 82 767 |
| 20 | Shader | 16 | 4,44–7,70 | 1,89–3,27 | 408 | 523 | 82 767 |
| 20 | Pevné části | 16 | 5,54–6,38 | 2,53–2,92 | 728 | 843 | 82 767 |
| 64 | Statika | 0 | 4,72–4,90 | 2,13–2,15 | 628 | 743 | 121 963 |
| 64 | Shader | 32 | 6,58–6,68 | 3,56–3,69 | 628 | 743 | 121 963 |
| 64 | Pevné části | 32 | 8,22–8,29 | 4,75–4,80 | 1 273 | 1 388 | 121 963 |

Všechna zvířátka v každé sérii ušla 107,9 px. Na konci série bylo při 5 zvířátkách v LOD 0/1/2 rozdělení 0/4/1, při 20 zvířátkách 0/16/4 a při 64 zvířátkách 14/37/13. Počty ve třech technikách se shodují. Při 64 zvířátkách využívají zapnuté varianty všech 32 slotů. Při 20 a 64 zvířátkách má shader stejný počet volání kresby a trojúhelníků jako statika. Pevné části přidají u 64 zvířátek 645 volání kresby a počet trojúhelníků zůstane stejný. Nejvyšší pozorovaný P95 snímku v měření je 8,29 ms.

Finální běh měření trval 24,6 s. Záznam a převod finálních ukázek trvaly 1 min 58 s. Osm výsledných MP4 má každé 18 s a 432 snímků. V individuálních a skupinových záběrech se animace skutečně vykreslila ve 300 snímcích na druh a techniku. V nadhledu ve vesnici se každé z pěti zvířátek skutečně animovalo ve 176 snímcích. Rozlišení je 864 × 540, srovnání vedle sebe má 1280 × 442. Výstupy jsou v `%TEMP%\vlacky-character-art-vi-c\media-final\`.

## Ověření a review

- Godot import vygeneroval a ověřil metadata nových skriptů. Finální cílená sada `view` má 5 647 kontrol bez selhání. Pokrývá výchozí statické šablony, obě techniky, smíšený strop, stabilitu cache, přepnutí jen jedné skupiny, LOD a uvolnění dílků při přesunu na nástupiště. Původní kontroly človíčků zůstávají zachované.
- Sonda na skutečných meshech vzorkovala každou fázi kroku ve 121 bodech pro každý druh a LOD 0/1 při plné síle. Obálky pohyblivých tlapek se nepřekrývaly. Nejnižší bod modelu ležel od statické základny nejvýše 2,0 mm nahoru. Sonda měří dílky ve vlastním prostoru modelu a vynechává původní odskok králíka, který se přičítá ve světě.
- Doplňková sonda provedla 206 kontrol v každé technice. Ověřila chůzi psa na rovině, původní výšku a pohup na mostku, usazení na mole a v autě, autobusu, vagonu i člunu. Rozchozený pes při přesunu na molo uvolnil slot ve stejném synchronizačním průchodu v obou technikách.
- Muse Ember 1.1 Max přes Muse Code. Implementace 21 min 8 s, první opravné kolo 20 min 2 s. V prvním kole implementace spadl import na dvou kompilačních chybách a první `view` běh odhalil špatné pořadí přípravy testu stropu. Po opravách obojí prošlo. Cílené běhy při opravách také odhalily regresi vyprázdnění cache človíčků při jejich vlastním přepnutí. Závěrečný běh ověřil obnovené původní chování i původní podmínku testu.
- Claude Sonnet 5.5 zkontroloval `6ebbc25` proti `683ed67`. První review trvalo podle časů vlákna přibližně pět minut a našlo tři P2 a dva P3. Po prvním opravném kole zkontroloval změny ještě jednou. Druhé opravné kolo odstranilo doběh animace na podložce a u cestujících, únik dočasných LOD záznamů, zbytečná cache metadata a zachovalo původní přepnutí človíčků. Pivoty zůstávají autorskými parametry. Geometrická sonda a 3D záběry pokrývají aktuální šablony.
- Záznamy, benchmarky a review proběhly na PC. Mobilní ověření zůstává otevřené. Šablona pevných částí se při návratu posledního zvířátka může znovu rozdělit, pokud se mezitím uvolnil poslední držitel. Měřené časy jsou pro ustálené scény.

- `Full` na čisté revizi `670f175` prošel jedním během všech 14 sad s 10 877 kontrolami a nulou selhání za přibližně 127 s. Výsledek je v `%TEMP%\vlacky-tests-25e371b913ab4fe88fe8f519b30844fe\results.json`.

## Předávací záznam pro společnou integraci

### Revize a rozsah

- Společný základ VI-A4 je `683ed67a0b34c3e72769e931f7fee7615f76c30a`. Jeho předkem je `bd9fd616995784d0fc2b13291df0c701fe88414a`.
- Kód, měření na PC a výtvarné schválení VI-C odpovídají `experiment/character-art-vi-c-animals` @ `670f1753fae2c164a8a8b55fc036db324c31cc84`. Následující commit přidává předávací dokumentaci.
- Prověřené integrační vstupy jsou `experiment/character-art-vi-animation` @ `0ee8fc9b979d2ba5e90a63d0702cf311c3cb5927` a `experiment/character-art-vi-b-people` @ `03f9896414ba5be8c7f8498db57dcbec0fecad0e`. Obě revize i schválená VI-C odpovídaly vzdáleným větvím před předáním.

Produkční soubory změněné od základu:

| Soubor | Úloha v VI-C |
|---|---|
| `scripts/view3d/animal_model.gd` | Značení vrcholů pro animaci při stavbě šablony |
| `scripts/view3d/animal_rig.gd` | Nový katalog částí, pivotů, fází kroku a generování deformace v GLSL |
| `scripts/view3d/animal_walk.gd` | Nová aplikace shaderu a pevných částí, dělení meshe a uvolnění instancí |
| `scripts/view3d/model_lod.gd` | Cache zvířecích šablon, invalidace podle účinné techniky a oznámení změny LOD |
| `scripts/view3d/person_walk.gd` | Sdílený stav a sloty, volba ovladače podle druhu, životnost odvozených dílů |
| `scripts/view3d/render_options.gd` | Požadavek `animal_walk_request` s výchozí hodnotou `off` a podpora při kopírování voleb |
| `scripts/view3d/world_view.gd` | Společný výběr držitelů, oddělené přepínání technik, podložky a korekce výšky |
| `scripts/world_state.gd` | Předání existující ujeté vzdálenosti a složky pohupu v DTO |

K oběma novým skriptům patří `.gd.uid`. Další změny zahrnují `tests/character_lod_checks.gd`, `tools/animal_walk_capture.gd` s UID, `ARCHITECTURE.md` a tento dokument.

### Rozhraní, ShapeSink a životnost

- `PersonWalk` vede jeden stav na postavičku a společnou sadu držitelů. `WorldView._refresh_walk_slots()` vybírá kandidáty z obou skupin. Sdílená volba techniky `PersonWalk.pick_technique()` respektuje požadavek skupiny a schopnosti zařízení. Při nepoužitelné technice zůstane statický mesh.
- `ShapeSink` v `scripts/view3d/person_model.gd` zůstává na této větvi ve stávající podobě. U človíčků ukládá do UV2 dvojici `(kód části, váha)` s váhami podle polohy vrcholu a zachovává recepty barev a oděvů. `AnimalModel` používá stejný formát UV2 ve vlastním staviteli a kódy z `AnimalRig`. Značky zvířecích částí mají váhu 0 nebo 1 a jejich číselník odpovídá zvířecím pivotům. Oba stavitele pečou data pouze do animovatelných šablon LOD 0/1 při účinně zapnuté animaci. Při případném sdílení části stavitele zachovej oddělené číselníky, váhy človíčků, statickou paritu a kontrakt dělení trojúhelníků pro pevné části.
- Živý kandidát v LOD 0/1 po získání slotu nabíhá a při zastavení dobíhá do neutrální pózy. Dobíhající držitel se započítává až do skutečného uvolnění. Při LOD 2, skrytí v kabině či přechodu zvířátka na podložku nebo do vozidla se animovaná instance uvolní okamžitě. Při výměně stylu, odstranění a resetu se držitel uklidí před zánikem modelu. Po změně LOD se technika a výška srovnají v tomtéž průchodu, aby běžný snímek nepřecházel mezi animovaným materiálem a statickou polohou se starou korekcí.
- Po doběhu shaderová cesta nahradí živý `MeshInstance3D` čerstvým statickým se stejnou geometrií, transformací, pořadím dítěte, vrstvami a stíny. Při rušení celého modelu zničí drženou instanci rovnou. U pevných částí se uvolní pivoty a obnoví jediný statický mesh. Přepnutí požadavku jedné skupiny zachová modely a živé držitele druhé.
- `PayloadPose.walk_distance` a `walk_bob` přenášejí existující stav. Korekce pohupu čtyř druhů platí při skutečně vykresleném kroku na volném terénu. Původní odskok králíka, výskok po dotyku a usazení na podložkách a ve vozidlech se řídí stávajícím stavem.

### Textové a sémantické konflikty

`git merge-tree` nad uvedenými revizemi má u všech párů společný základ `683ed67`. VI-A5 + VI-B prošly textově čistě. VI-A5 + VI-C i VI-B + VI-C mají textový konflikt pouze v `scripts/view3d/world_view.gd`. Stejný soubor je konfliktní při přidání VI-C k výslednému stromu VI-A5 + VI-B s explicitním základem. Sonda pracovala pouze s Git objekty, bez změny větví, indexu nebo checkoutu.

| Místo | Co při integraci zachovat a zkontrolovat |
|---|---|
| `WorldView._sync_payloads()` | Z VI-A5 zachovat LOD človíčků při přepnutí, z VI-C zachovat LOD zvířátek, čištění jejich držitelů a samostatné obnovování skupin. Dočasnou mapu úrovní spotřebovat nebo zahodit v témž průchodu. Při změně človíčků zachovat jejich původní reset rigid cache a živé instance zvířat. |
| `WorldView._refresh_walk_slots()` | Použít strop a pravidla snížení limitu VI-A5. Zaplněné sloty zahrnují shader, pevné části a doběh obou skupin. Zachovat okamžité uvolnění zvířat na podložkách a ve vozidlech a obnovení výšky po výměně techniky. |
| `WorldView` a `PersonWalk` | Odstranit pilotní bránu `rigid_pilot_ok` podle VI-B z definice, počítadla v `_sync_payloads()`, výběru kandidátů a starých testů. Zachovat materiál, techniku a podmínky pro zvířata z VI-C. V nevyřešeném výsledném stromu zůstávají volání již odstraněné brány. |
| `RenderOptions`, `ModelLOD`, testy | Nula musí účinně vypnout obě skupiny a zabránit pečení UV2 zvířat i človíčků. Stejná normalizace musí platit pro výběr techniky, šablony a `copy()`. I v textově automaticky spojených testech zůstaly čtyři odkazy na starý `PersonWalk.MAX_ANIMATED`. Převést je podle významu na efektivní limit výhledu nebo `MAX_ANIMATED_LIMIT`. |
| `experiments/view3d/walk_benchmark.gd` | Pro budoucí měření vzít opravenou sondu VI-A5, která při měření 3D současně nekreslí 2D mapu a lištu. Nástroje VI-B a VI-C slouží i k samostatným záběrům a kontrolám. |

### Jeden rozpočet a sdílený buffer shaderu

**Dva limity po 32 dovolí 64 držitelů a mohou vyčerpat jeden globální buffer Compatibility.** Rozpočet má být společný pro človíčky, zvířátka, shader i pevné části. Pro integraci použít jednu normalizovanou hodnotu VI-A5 `0/8/16/32` přes `WorldView._walk_animated_limit()`. Interní název `RenderOptions.person_walk_max_animated` lze pro první integrační krok zachovat kvůli existujícím volajícím, jeho hodnota se uplatní na obě skupiny. Obě žádosti o techniku mají nadále výchozí hodnotu `off`.

Jeden výběr nejbližších animovatelných postav s existující hysterezí už obě skupiny dokáže obsloužit. Při snížení kladného limitu dobíhající držitelé zabírají místo a žádný nový držitel nesmí navýšit obsazení. Nula obě skupiny uvolní cestou vypnutí. Tvrdý strop 32 je horní mez experimentu. Pro mobilní profil vyber konkrétní hodnotu až podle měření obou skupin ve stejné scéně. Vedle slotů držitelů měř i fyzický počet živých shaderových instancí.

Človíček předává `walk_swing`, zvířátko `animal_phase` a `animal_strength`. Na Compatibility rezervuje každý `GeometryInstance` RID s `instance uniform` blok 16 položek stejného globálního bufferu bez ohledu na počet těchto parametrů. Při předpokladu 16 KiB a 16 B na položku představuje 32 instancí 512 položek, tedy přibližně 8 KiB. Rezerva patří ostatním uživatelům bufferu. Počítej společně i více souběžných aktivních 3D pohledů, pokud v integraci sdílejí renderer. Ověř opakované nabývání a skutečné uvolňování RID. Samotná výměna materiálu alokaci neuvolní. Pevné části používají standardní materiál bez těchto bloků a jejich místo ve společném rozpočtu kryje CPU, stíny a volání kresby.

### Modelová cache a limity technik

- Zvířecí šablona je sdílená podle druhu a LOD. Aktivní sada má až 15 šablon a nejvýš 10 zdrojů pro animované LOD 0/1. Změna účinného značení UV2 nebo generace světa vyřazuje příslušné šablony. Při změně LOD a stylu hlídej, že odvozené díly patří k novému zdrojovému meshi.
- VI-C má odvozenou rigid cache zvířat s mezí 16 položek a zachovává dosavadní cache človíčků s mezí 64. Obě používají identitu zdrojového meshe. Živý zdroj se nevyřazuje a sdílí se mezi držiteli. Po uvolnění posledního zvířátka se mohou jeho díly při příštím rozběhu znovu vytvořit. Shodné druhy a stávající LOD mají využívat stejné části.
- Pro integraci navrhuji jeden společný rozpočet odvozených zdrojů, například 64 jako v současné cache človíčků. Zachovej připnutí živých zdrojů, odloženou invalidaci při změně oděvu nebo LOD a uvolnění při resetu. Reset jedné skupiny smí odstranit pouze zdroje, které druhá skupina nepotřebuje. Sleduj celkovou paměť i cenu studeného rozdělení meshe. Počet variant človíčků narostl ve VI-B a na mobilu ještě nemáme cenu častých výměn slotů, LOD a oděvů.
- Shader dělá jemné deformace s jedním neprůhledným meshem na zvíře. Pevné části zachovávají hlavní krok, u kočky a psa i ocas. Používají 3 meshe u králíka, 6 u kočky i psa a 5 u želvy i srnky. Hlavy a ouška jsou ve fallbacku pevné. Statika používá jediný mesh a ponechává původní pohup. Tabulka pohybů a výsledky PC výše patří k revizi `670f175`.

### Otevřené body pro mobilní ověření

- Galaxy Tab A7 a Moto G73 přeměřit opravenou 3D sondou s reálným pohybem, společnou scénou človíčků a zvířátek a limity 0/8/16/32. Zaznamenat P95 celého snímku, počet snímků nad 40 ms na A7 a 33,3 ms na G73, draw calls, držitele a chyby alokace. Porovnat statiku, shader tam, kde je podporovaný, pevné části a relevantní smíšený režim.
- G73 přeměřit kvůli původní sondě se souběhem 2D a 3D. Na PowerVR ponechat ochranu VLACKY-5 a prověřit volbu pevných částí i bezpečný přechod ke statice. Mobilní shader zvířat zůstává neověřený.
- Za jízdy ověřit snížení limitu, nulu, rychlý obrat kamery, návrat z LOD 2, změny oděvu, nástup a výstup a přepnutí do neaktivního 3D. Prověřit dlouhý běh s opakovaným uvolněním shaderových RID a kolísáním odvozené cache. Společný strom zatím nemá integrovaný běh testů.

### Kandidáti pro Character Art VI-D

- Výraznější pružení králičích oušek.
- Hravější vrtění psím ocáskem a jemnější pohyb kočičího ocásku.
- Rozhlížení a drobné klidové animace.
- Jemný doprovodný pohyb těla.
- Srnka jako perspektivní kandidát pro budoucí kosterní animaci.

## Reprodukce

Spusť z kořene worktree. Videa a výpis měření ukládej do dočasného adresáře.

```powershell
$viOutput = Join-Path $env:TEMP 'vlacky-character-art-vi-c'
& $env:GODOT_CONSOLE --path . --rendering-method gl_compatibility --rendering-driver opengl3 --fixed-fps 24 --script res://tools/animal_walk_capture.gd -- "--out=$viOutput" --mode=shader --shot=all
& $env:GODOT_CONSOLE --path . --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tools/animal_walk_capture.gd -- "--out=$viOutput" --action=measure
```

Pro skupinu použij `--shot=group`, pro vesnici `--shot=village` a pro pevné části `--mode=rigid`. Záběry mají 24 snímků za sekundu. Oddělené série snímků lze převést na MP4 například pomocí `ffmpeg -framerate 24 -i frame_%04d.jpg -c:v libx264 -pix_fmt yuv420p -movflags +faststart zaber.mp4`.

Celou regresní sadu spustí `powershell -NoProfile -File tests/run.ps1 -Profile Full -Jobs 3 -TimeoutSeconds 300`. Časový limit je nastavený pro souběh tří sad. Výsledky ukládá runner do adresáře `%TEMP%\vlacky-tests-*`.
