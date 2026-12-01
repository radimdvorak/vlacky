# Lodičky na jezírku – výtvarný 3D prototyp

Doporučuji **klasickou plachetnici se světlou trojúhelníkovou plachtou**. Zvednutá špička trupu, plachta před stěžněm a nízká záď s lavicí dávají stejný směr i v malém nadhledu. Měděná varianta má širokou hlavu plachty a teplý spodní díl. V detailu působí o něco textilněji, v dálce teplý díl ubírá světlý kontrast. Obě varianty používají stejný trup a stejné rozměry.

## Galerie

Godot 4.7.2, OpenGL 3.3 Compatibility, RTX 4060 Laptop GPU, výstup 1280 × 800. Ateliér používá 2× MSAA. Nadhled, záběry brázdy a vzdálenostní průchod jsou bez MSAA. Jezírko staví herní `WorldView` z polygonu v `WorldState` se skutečnou vodou a břehem ze `scenery.gd`. Okolí používá herní dům, koleje, chodník a stromy. Nadhled má stejnou geometrii kamery jako `ViewMode`.

| Co porovnat | Rendery |
|---|---|
| Dva výtvarné návrhy | [Klasická vlevo, měděná vpravo](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/boat-variants.png>) |
| Samostatná plachetnice | [Příď](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/boat-bow.png>), [Bok](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/boat-profile.png>), [Záď](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/boat-stern.png>) |
| Skutečný herní model postavičky | [Šikmo zepředu](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/boat-passenger-bow.png>), [Ze zádi](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/boat-passenger.png>), [Čelně proti stěžni](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/boat-passenger-head-on.png>) |
| Malování trupu zblízka | [Bez spár](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/hull-plain.png>), [Se spárami](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/hull-painted.png>) |
| Kamera na zádi | [Na ose](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/onboard-aft-center.png>), [Stranou](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/onboard-aft-offset.png>) |
| Z přídě zpět na postavičku | [Na ose](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/onboard-bow-back.png>), [Stranou](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/onboard-bow-offset.png>) |
| Výhled vpřed v úrovni očí | [Na ose](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/onboard-eyes-forward.png>), [Stranou](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/onboard-eyes-offset.png>) |
| Všechny úrovně vedle sebe | [LOD 0, 1 a 2 zleva](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/boat-lods.png>) |
| Průchod vzdáleností | [139 px · LOD 0](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/lod-zoom-139.png>), [132 px · LOD 1](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/lod-zoom-132.png>), [53 px · LOD 1](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/lod-zoom-53.png>), [49 px · LOD 2](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/lod-zoom-49.png>), [35 px · LOD 2](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/lod-zoom-35.png>) |
| Přístav a plavba | [U mola](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/boat-pier.png>), [S brázdou](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/boat-wake.png>), [Stejný pohled bez brázdy](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/boat-no-wake.png>), [Herní nadhled při plavbě](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/lake-sailing.png>) |
| Brázda nízko nad hladinou | [Fáze 1](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/wake-low-0.png>), [Fáze 2](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/wake-low-1.png>), [Fáze 3](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/wake-low-2.png>) |
| Čtyři období v 3D | [Jaro](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/lake-spring.png>), [Léto](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/lake-summer.png>), [Podzim](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/lake-autumn.png>), [Zima](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/lake-winter.png>) |
| Večer | [Detail mola](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/boat-evening.png>), [Herní nadhled](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/lake-evening.png>) |

Galerie obsahuje 49 PNG a pás šesti snímků zatáčky a [`geometry.json`](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/geometry.json>) s počty vrcholů, ploch, trojúhelníků, kroky LOD a statistikou vykreslení po snímcích. PNG a JSON jsou dočasné výstupy. Lze je obnovit následujícím příkazem z kořene repozitáře s grafickým Godotem dostupným jako `godot` nebo jeho plnou cestou.

```powershell
$boatOutput = Join-Path ([IO.Path]::GetTempPath()) 'vlacky-boats-gallery-v3'
$boatLog = Join-Path ([IO.Path]::GetTempPath()) 'vlacky-boats-godot.log'
godot --path . --log-file $boatLog `
  --rendering-method gl_compatibility --rendering-driver opengl3 `
  --script res://experiments/view3d/boats_gallery.gd -- "--out=$boatOutput"
```

## Geometrie a měřítko

[`boats_models.gd`](../experiments/view3d/boats_models.gd) vytváří indexované `ArrayMesh`. Trup vzniká z obrysů v několika výškách. Normály jsou vyhlazené podél boků a hrany mezi pásy zůstávají výraznější. Plachta i vlajka mají neprůhlednou geometrii z obou stran. Lavice, stožár a paluba jsou součástí stejné vykreslovací plochy. Barva a malované stínování jsou ve vrcholových barvách. Dvě mírně zvlněné spáry na bocích trupu v LOD 0 přidává sdílená neprůhledná textura RGB 128 × 64 s mipmapami. S texturou i bez ní naměřil detail 230 trojúhelníků a jeden draw call. Modely se kešují pro každou kombinaci varianty, LOD a zimní verze. Trup a molo používají matný materiál. Blízký trup používá jeho texturovanou variantu. Brázda má vlastní neprůhledný materiál se stejnými parametry osvětlení jako hluboká voda.

| Model | LOD 0 | LOD 1 | LOD 2 | Plochy na úroveň |
|---|---:|---:|---:|---:|
| Klasická plachetnice | 230 | 134 | 92 | 1 |
| Měděná plachetnice | 230 | 134 | 96 | 1 |
| Zimní klasická plachetnice v galerii | 230 | — | — | 1 |
| Herní postavička | 1 944 | 376 | 60 | 1 |
| Molo včetně vlajky | 240 | — | — | 1 |
| Zimní molo včetně vlajky | 240 | — | — | 1 |
| Brázda včetně dvou menších vlnek | 64 | — | — | 1 |

Čísla jsou skutečné trojúhelníky vygenerovaných meshů, čtené z délky indexů. Molo je statický model bez vlastního LOD. Zimní generátor lodi přijímá všechny tři úrovně, galerie měří jeho blízkou variantu. Zimní barva prken a lavice je zapsaná do stejné plochy. Brázda chybí u stojící loďky a na ledu. Prototyp ji navíc skryje v LOD 2 a tam, kde by zasáhla mělčinu nebo molo.

Loď měří přibližně **1,58 × 0,72** ve scéně, při `WorldView.SCALE = 0.02` je to 79 × 36 jednotek mapy. Paluba je přibližně 0,107 nad vodoryskou. Dno trupu zasahuje 0,076 pod ni. V galerii je vodoryska na 0,019 a brázda na 0,033. Kraj prken mola je přibližně 0,20 nad herní rovinou. Rozdíl mezi molem a palubou vychází asi na 0,07. Pro skutečný pěší nástup vyzkoušet přechod ze sucha na molo a od boku na palubu. Herní postavička používá sdílený mesh z `ModelLOD.mesh("person", …)` a ukázka ji staví na palubu před lavicí. Sedící póza je samostatný výtvarný krok, pokud ji budeme chtít.

## Pozorování z renderů

- **Cestující.** Světlá plachta vpředu nechává postavičku dobře čitelnou ze strany, ze zádi i v herním nadhledu. Při pohledu přímo po podélné ose část obličeje zakrývá stěžeň. Při zkoušce přímo na palubě stěžeň uprostřed zakryl výhled v první osobě. Při pohledu zpět z přídě zakryla plachta většinu obličeje. Posun kamery do strany o 0,18 pro výhled vpřed uvolnil střed záběru. Posun o 0,13 z testované středové polohy při pohledu zpět odkryl oči i nos. Navrhuji pro případnou palubní kameru začít stranovým posunem za zachování neprůhledné plachty. Doporučené finální pozice prototypu jsou níže.
- **Směr a LOD.** Automatický průchod v galerii volá přímo stávající `ModelLOD.level()` s hranicemi 160/60 px a jeho hysterezí. Při oddálení zůstal LOD 0 na 139 px a přešel na LOD 1 při 132 px. LOD 1 zůstal na 53 px a přešel na LOD 2 při 49 px. Návrat držel LOD 2 na 62 px a změnil ho na LOD 1 při 71 px. Kontrola potvrdila stejný obalový kvádr mezi úrovněmi. Při 35 px zůstává čitelný trup a základní trojúhelník plachty, drobnosti sedadla a ráhna už nemají výtvarnou váhu. Přepínání prototypu běží jen uvnitř galerie.
- **Původní nízké záběry brázdy.** V nízkých záběrech byl vidět stejný základní tvar ve všech třech polohách, bez zjevných záblesků z překryvu s hladinou. Dva různě dlouhé hlavní tahy a dvě menší vlnky mají okraje a konce tónované do barvy denní hluboké vody. Statické vzorky nepokrývají časové třpytění na telefonu. Navazující zkouška denního a večerního osvětlení je níže. V úzkém místě brázdu vynechat nebo zkrátit podle skutečné dráhy. Galerie kontroluje, že při stání u mola leží celý obal trupu uvnitř skutečně renderovaného obrysu vody.
- **Draw calls.** V ateliéru hlásil viewport pro loďku jeden viditelný draw call a s postavičkou dva. Záběr plavby se stejnou kamerou měl 71 viditelných volání bez brázdy a 72 s ní, s rozdílem přesně 64 vykreslených primitiv. Absolutní počty v krajině zahrnují okolí. Prototyp nepřidává stínové průchody pro vlastní objekty. U mola lze při integraci zkusit stávající levné malované stíny, pokud bude působit odtrženě od břehu.
- **Období.** Jaro, léto a podzim používají stejnou loď a molo se skutečným sezónním okolím. Zimní záběr používá herní led, sníh na prknech, palubě i čepičkách sloupků a plachetnici posazenou dnem na led. Večer používá současné herní osvětlení. Světlá plachta je stále čitelná i bez vlastní lampy. 2D výtvarná podoba a noční varianta jsou mimo rozsah 3D prototypu.

## Schválená podoba a kamera

Schválená klasická plachetnice má světlou trojúhelníkovou plachtu a matný červenohnědý trup. Dvě namalované spáry zůstávají jen v LOD 0. Měděná varianta je srovnávací vzorek v galerii.

**Výchozí palubní pohled doporučuji nad zádí.** Kamera je v místních souřadnicích lodi na `(-1.55, 0.95, 0.36)`. Je vidět postavička i lavice a stěžeň zasahuje jen úzký pruh. Pohled cestujícího z `(-0.11, 0.562, -0.26)` uvolní střed výhledu posunem stranou. Plachta zůstává v pravé části obrazu a je součástí pocitu jízdy. V první osobě galerie skryje model vlastního cestujícího. Rozhlížení používá místní úhly yaw/pitch, takže sleduje natočení trupu. [Nad zádí](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/camera-chase.png>) · [Očima cestujícího](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/camera-eyes.png>) · [Doleva](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/camera-look-left.png>) · [Doprava](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/camera-look-right.png>)

## Kontrola brázdy

- Přímý a obloukový záběr používají stejnou neprůhlednou kresbu se dvěma různě dlouhými tahy a dvěma drobnými vlnkami. Obloukový vzorek kopíruje poloměr dráhy a jeho mesh se za pohybu znovu nevytváří. Galerie vykreslila souvislou posloupnost 24 poloh, z nichž šest je na kontrolním pásu. [Zatáčení](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/wake-turn-contact.png>)
- Materiál používá albedo hluboké vody `#5f9fb2`, stejnou drsnost 0,32 a specular 0,6 jako hladina. Osvětlení tak tónuje okraje spolu s vodou. Ve dne i večer je patrný tah a jeho konce se rozplývají. [Den](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/wake-turn-day.png>) · [Večer](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/wake-turn-evening.png>)
- Brázda se při zastavení a v LOD 2 skryje. V testu změny vzdálenosti se po přechodu do LOD 2 znovu neobjevila. Při přiblížení k molu se skryje, jakmile se její obal nevejde do hluboké vrstvy nebo protne obdélník mola. V kontrolovaných renderovaných polohách nebyl vidět z-fighting. Testovaný obrys hluboké vody je konvexní. Při integraci do různě tvarovaných jezer použít ověřený koridor nebo oříznutí. [U mola](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/wake-near-pier.png>) · [Stojící](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/wake-stopped.png>) · [V dálce](<C:/Users/drad/AppData/Local/Temp/vlacky-boats-gallery-v3/wake-far.png>)

## Rozhraní pro implementaci

- Generátor `boats_models.gd` držet jako jednu instanci u rendereru. `boat(lod, variant, winter)`, `pier(flag, winter)` a `wake(phase, turn_radius)` vracejí sdílené indexované meshe. Instalovat do běžné scény přes stávající cestu `ModelLOD`. Póza, vlajka v HUD a výběr kamery mají zůstat stavem instance. Stejný tvar nemá vznikat pro každou loď. Pole lodí nesmí vstupovat do klíče statické přestavby terénu.
- Herní stav dodá stabilní ID, souřadnice v mapě a směr přídě (lokální +X), výšku vodní vrstvy, rychlost, stav led/držení/stání, příznak bezpečné vodní plochy a případného cestujícího. Cestující používá existující `Cargo`, opěrný místní bod je `Art.PASSENGER`. Molo dodá transformaci, sezónu, index vlajky, suchý vstup a vodní nástupní bod podle `boats-concept.md`.
- Galerie a benchmark používají pevný okruh. Herní renderer dostane omezený počet posledních bodů dráhy, případně kvantované zakřivení. Cache variant držet omezenou. Brázda potřebuje jednotný zdroj parametrů aktuální vodní vrstvy. Kamera použije lokální transformaci a omezený yaw/pitch. Zobrazení nemá rozhodovat o nástupu, výběru mola ani trase.

## Moto G73

Profil `gameplay_boats`, fixture `regular`, Godot 4.7.2, OpenGL ES 3.2 Compatibility na PowerVR BXM-8-256. Všechny případy mají stejné herní UI, viewport 2000 × 900, automatickou změnu rozlišení vypnutou a 12 s normálního časování po zahřátí. Lodní model se pohybuje po výtvarné dráze. Okolní provoz je skutečná simulace. Ve všech případech se auta souhrnně posunula přibližně 6 102–6 114 jednotek a vlaky přibližně 1 550 jednotek. Před snímkem se pozastaví až po ukončení časované části.

| Pohled | Průměr (ms) | P95 (ms) | Max (ms) | Draw calls (průměr) | PSS aplikace (MiB) |
|---|---:|---:|---:|---:|---:|
| Referenční nadhled | 29,08 | 34,55 | 46,94 | 291,26 | 439,0 |
| Loď, postavička a molo, bez brázdy | 29,04 | 35,82 | 55,09 | 294,14 | 451,8 |
| Totéž, s brázdou | 29,46 | 34,58 | 56,02 | 295,03 | 452,7 |
| Nízká kamera nad zádí | 27,71 | 33,50 | 57,41 | 200,05 | 453,0 |
| Opakovaná reference | 30,34 | 35,86 | 52,61 | 291,16 | 454,3 |

Aktivní brázda přidala proti stejné scéně bez brázdy **0,42 ms v průměru a 0,89 draw callu**. Rozdíl P95 mezi dvěma referencemi byl 1,32 ms. Z pořadí P95 jednotlivých průchodů nelze vyvodit zrychlení brázdou ani spolehlivě oddělit přírůstek od kolísání. Při rozlišení 2000 × 900 chyběla rezerva pro P95 ≤ 33,3 ms už v referenci. Nízký pohled kreslí menší část krajiny a má jinou referenci pro případné budoucí A/B.

Druhý běh proběhl přes `-ReuseInstalled` se stejným APK. P95 byl 34,41 a 36,00 ms v referencích, 34,55 ms bez brázdy, 35,53 ms s brázdou a 32,76 ms nad zádí. Brázda přidala **0,38 ms v průměru a 0,84 draw callu** proti stejnému záběru bez ní. Dva běhy tedy ukazují přírůstek průměru 0,38–0,42 ms. P95 nízkého pohledu se v obou bězích pohyboval kolem cíle. [Druhý běh a snímky](<C:/Users/drad/AppData/Local/Temp/vlacky-tablet-3d-c47e124a99114d2d8760d30f86f8562a/>)

PSS je údaj o celém procesu z `dumpsys meminfo` po případu. Ovlivňují ho i cache předchozích průchodů. Opakovaná reference má vyšší PSS než varianty s loďkou. Log uvádí odhady časů hlavní smyčky a renderovací fáze. Oddělený čas GPU a čistý CPU čas nebyly k dispozici.

[Snímek reference](<C:/Users/drad/AppData/Local/Temp/vlacky-tablet-3d-46bd513349464265be8232993f8ebe15/base.png>) · [Bez brázdy](<C:/Users/drad/AppData/Local/Temp/vlacky-tablet-3d-46bd513349464265be8232993f8ebe15/no_wake.png>) · [S brázdou](<C:/Users/drad/AppData/Local/Temp/vlacky-tablet-3d-46bd513349464265be8232993f8ebe15/wake.png>) · [Nad zádí](<C:/Users/drad/AppData/Local/Temp/vlacky-tablet-3d-46bd513349464265be8232993f8ebe15/low.png>) · [Výsledky a metodika JSON](<C:/Users/drad/AppData/Local/Temp/vlacky-tablet-3d-46bd513349464265be8232993f8ebe15/results.json>) · [Log](<C:/Users/drad/AppData/Local/Temp/vlacky-tablet-3d-46bd513349464265be8232993f8ebe15/gameplay_boats.log>)

Na telefonu jsem prohlédl obě varianty nadhledu a nízký pohled. Brázda leží na hladině, u mola nepřekrývá prkna a ve srovnatelném pohledu bez ní je hladina čistá. Podrobné časové třpytění při souvislém přiblížení je ještě potřeba ověřit na zařízení.

```powershell
.\tools\experiment-3d-android.ps1 -Device '<Moto nebo A7 z adb devices>' `
  -Profile gameplay_boats -Fixture regular -KeepInstalled -RenderingMethod gl_compatibility
```

Benchmark zůstává nainstalovaný jako `cz.vlacky.hra.benchmark`. Opakování na stejném zařízení umožňuje `-Apk <cesta> -ReuseInstalled`. Herní instalace a uložený svět se nepoužívají.

## Co ověřit na Galaxy Tab A7

Až bude tablet dostupný, zopakovat `gameplay_boats` při normálním časování. Cíl je P95 ≤ 40 ms. Porovnat průměr, P95, maximum a rozdíly proti oběma referencím. Zkontrolovat čitelnost postavičky, hladinu, konce brázdy při souvislém zoomu, obrat u mola a večerní záběr. Před vydáním je vhodné prověřit i delší běh a více jezer. Zimní materiály byly ověřeny v PC 3D galerii. 2D výtvarná podoba patří k následné implementaci.

[`boats_gallery.gd`](../experiments/view3d/boats_gallery.gd) používá vlastní scénu mimo běžný vstup hry, bez přepravy a ovládání. Záběry plavby posouvají model v několika určených polohách. Při běhu v sandboxu Godot hlásil zápis mezipaměti shaderů a čtení systémového úložiště certifikátů. Výstup i vlastní kontroly galerie proběhly a proces skončil s kódem 0.
