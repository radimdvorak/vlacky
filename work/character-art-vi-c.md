# Character Art VI-C – animace zvířátek

Experiment pro PC vychází z `683ed67`, potomka `bd9fd61`. Cílem je výtvarné schválení pohybu pěti stávajících dřevěných zvířátek a pozdější společná integrace s VI-A5 a VI-B. V herní konfiguraci jsou animace zvířátek vypnuté.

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

Všechna zvířátka v každé sérii ušla 107,9 px. Na konci série bylo při 5 zvířátkách v LOD 0/1/2 rozdělení 0/4/1, při 20 zvířátkách 0/16/4 a při 64 zvířátkách 14/37/13. Počty ve třech technikách se shodují. Při 64 zvířátkách využívají zapnuté varianty všech 32 slotů. Shader má v této scéně stejný počet volání kresby a trojúhelníků jako statika. Pevné části přidají u 64 zvířátek 645 volání kresby a počet trojúhelníků zůstane stejný. Nejvyšší pozorovaný P95 snímku v měření je 8,29 ms.

Finální běh měření trval 24,6 s. Záznam a převod finálních ukázek trvaly 1 min 58 s. Osm výsledných MP4 má každé 18 s a 432 snímků. V individuálních a skupinových záběrech se animace skutečně vykreslila ve 300 snímcích na druh a techniku. V nadhledu ve vesnici se každé z pěti zvířátek skutečně animovalo ve 176 snímcích. Rozlišení je 864 × 540, srovnání vedle sebe má 1280 × 442. Výstupy jsou v `%TEMP%\vlacky-character-art-vi-c\media-final\`.

## Ověření a review

- Godot import vygeneroval a ověřil metadata nových skriptů. Finální cílená sada `view` má 5 647 kontrol bez selhání. Pokrývá výchozí statické šablony, obě techniky, smíšený strop, stabilitu cache, přepnutí jen jedné skupiny, LOD a uvolnění dílků při přesunu na nástupiště. Původní kontroly človíčků zůstávají zachované.
- Sonda na skutečných meshech vzorkovala každou fázi kroku ve 121 bodech pro každý druh a LOD 0/1 při plné síle. Obálky pohyblivých tlapek se nepřekrývaly. Nejnižší bod modelu ležel od statické základny nejvýše 2,0 mm nahoru. Sonda měří dílky ve vlastním prostoru modelu a vynechává původní odskok králíka, který se přičítá ve světě.
- Doplňková sonda provedla 206 kontrol v každé technice. Ověřila chůzi psa na rovině, původní výšku a pohup na mostku, usazení na mole a v autě, autobusu, vagonu i člunu. Rozchozený pes při přesunu na molo uvolnil slot ve stejném synchronizačním průchodu v obou technikách.
- Muse Ember 1.1 Max přes Muse Code. Implementace 21 min 8 s, první opravné kolo 20 min 2 s. V prvním kole implementace spadl import na dvou kompilačních chybách a první `view` běh odhalil špatné pořadí přípravy testu stropu. Po opravách obojí prošlo. Cílené běhy při opravách také odhalily regresi vyprázdnění cache človíčků při jejich vlastním přepnutí. Závěrečný běh ověřil obnovené původní chování i původní podmínku testu.
- Claude Sonnet 5.5 zkontroloval `6ebbc25` proti `683ed67`. První review trvalo podle časů vlákna přibližně pět minut a našlo tři P2 a dva P3. Po prvním opravném kole zkontroloval změny ještě jednou. Druhé opravné kolo odstranilo doběh animace na podložce a u cestujících, únik dočasných LOD záznamů, zbytečná cache metadata a zachovalo původní přepnutí človíčků. Pivoty zůstávají autorskými parametry. Geometrická sonda a 3D záběry pokrývají aktuální šablony.
- Záznamy, benchmarky a review proběhly na PC. Mobilní měření a vizuální schválení zůstávají otevřené. Šablona pevných částí se při návratu posledního zvířátka může znovu rozdělit, pokud se mezitím uvolnil poslední držitel. Měřené časy jsou pro ustálené scény.

Větve VI-A5 a VI-B mají vlastní integraci. Tento experiment je určený k výtvarnému schválení a zachovává výchozí statický režim.

## Reprodukce

Spusť z kořene worktree. Videa a výpis měření ukládej do dočasného adresáře.

```powershell
$viOutput = Join-Path $env:TEMP 'vlacky-character-art-vi-c'
& $env:GODOT_CONSOLE --path . --rendering-method gl_compatibility --rendering-driver opengl3 --fixed-fps 24 --script res://tools/animal_walk_capture.gd -- "--out=$viOutput" --mode=shader --shot=all
& $env:GODOT_CONSOLE --path . --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tools/animal_walk_capture.gd -- "--out=$viOutput" --action=measure
```

Pro skupinu použij `--shot=group`, pro vesnici `--shot=village` a pro pevné části `--mode=rigid`. Záběry mají 24 snímků za sekundu. Oddělené série snímků lze převést na MP4 například pomocí `ffmpeg -framerate 24 -i frame_%04d.jpg -c:v libx264 -pix_fmt yuv420p -movflags +faststart zaber.mp4`.

Celou regresní sadu spustí `powershell -NoProfile -File tests/run.ps1 -Profile Full -Jobs 3 -TimeoutSeconds 300`. Časový limit je nastavený pro souběh tří sad. Výsledky ukládá runner do adresáře `%TEMP%\vlacky-tests-*`.
