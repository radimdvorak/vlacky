# Maintenance VII-C – rozlišení 3D bufferu na Galaxy Tab A7

Základ je schválené VII-B na `f778a23`. Změny jsou omezené na experimentální sondu a tento zápis. Produkční volba rozlišení zůstává k rozhodnutí po prohlédnutí snímků.

## Jak se rozlišení volí dnes

- `scripts/device_profile.gd` přiřazuje Adrenu 610 pohyblivý faktor 1,0 a statický 1,25. `scripts/view3d/view_mode.gd` dovoluje statické zvýšení v širokém nadhledu a v kabině lokomotivy. Přiblížený nadhled zůstává na základním faktoru. Pohyb kamery statické zvýšení dočasně vypíná. Mlha automatický faktor dále snižuje.
- `current_render_factor()` před automatikou upřednostní pevný limit profilu nebo explicitní `render_factor`. Jinak vynásobí automatický faktor stupněm současného frame guardu a uplatní spodní mez 0,5. `_resize()` mění velikost 3D SubViewportu a natahuje jeho obraz do hlavního pohledu. Velikost kořenového viewportu, 2D mapa, rozměry UI a výstup na displej tímto faktorem řízené nejsou. Logický projektový raster a nativní rozměr displeje jsou různé veličiny.
- `scripts/view3d/frame_guard.gd` má stupně 100 %, 85 % a 70 %. S rozpočtem slabého GPU 40 ms poklesne po okně 90 vzorků, kdy je nad rozpočtem víc než 5 % snímků. Při spuštění má 3 s na ustálení, po změně velikosti 1,5 s. Zpět se pokouší přejít po 15 s s rezervou nebo po 30 s v rámci zkušebního zvýšení. Při oscilaci prodlužuje interval až na 120 s. Dolní mez regulace je 70 % aktuálního automatického základu, takže stejný stupeň může v kabině odpovídat jinému počtu pixelů než v nadhledu. Přepnutí mění fyzický buffer bez postupného přechodu ostrosti.

## Metodika

Jeden Galaxy Tab A7 (SM-T500), Compatibility, skutečný čas a aktivní 3D na displeji. Oddělený balíček `cz.vlacky.hra.benchmark`, explicitní zařízení a `-KeepInstalled`. Žádný souběžný benchmark na tabletu. Pevná ramena mají frame guard vypnutý. Mění se rozměr skutečné textury 3D SubViewportu pomocí `render_factor`, tedy stejná veličina, kterou mění regulátor. 85 % os znamená přibližně 72 % pixelů, 70 % os přibližně 49 %.

`regular` používá produkční herní profil `hitch_gameplay` s vypnutou chůzí a bez atribučních sond. Pro nadhled a kabinu samostatně sbírá 17 s, z nichž 5 s vynechávám. Zaznamenávám celé snímky. Nastavení hlásilo VSync 1 a limit FPS 0 ve všech ramenech regular. VSync 1 je stav nahlášený enginem a neříká, kdy snímek doputoval k fyzickému panelu. Podíly jsou počítány striktně nad zadanou hranicí. PNG z `adb screencap` vzniká až po měření, kdy je simulace pozastavená a balíček v popředí. V nadhledu regular je kamera stejná; u kabiny je kamera připevněná k jedoucímu vlaku, jeho koncová poloha se může o průběžný posun řízení a čas lišit.

Hodnota `video_memory_bytes` je údaj Godot RenderingServer. Podává ji renderer a nelze ji interpretovat jako celkovou paměť procesu nebo fyzické využití sdílené paměti GPU.

## Pevná měřítka na A7

| Scéna | Měřítko | 3D px | Snímky | P50 / P95 / P99 (ms) | >33,3 / >40 / >50 ms | Paměť rendereru (MiB) |
|---|---:|---:|---:|---:|---:|---:|
| Regular, nadhled | 100 % | 1280 × 768 | 421 | 28,49 / 35,84 / 37,19 | 12,4 % / 0,0 % / 0,0 % | 138,6 |
| Regular, nadhled | 85 % | 1088 × 653 | 478 | 25,09 / 30,38 / 32,96 | 0,2 % / 0,0 % / 0,0 % | 136,5 |
| Regular, nadhled | 80 % | 1024 × 614 | 504 | 23,73 / 25,89 / 27,64 | 0,4 % / 0,2 % / 0,2 % | 135,9 |
| Regular, nadhled | 70 % | 896 × 538 | 545 | 21,99 / 23,60 / 24,75 | 0,0 % / 0,0 % / 0,0 % | 132,7 |
| Regular, kabina | 100 % | 1600 × 960 | 465 | 26,26 / 30,54 / 33,58 | 1,5 % / 0,0 % / 0,0 % | 142,9 |
| Regular, kabina | 85 % | 1360 × 816 | 534 | 22,39 / 25,29 / 26,39 | 0,0 % / 0,0 % / 0,0 % | 139,6 |
| Regular, kabina | 80 % | 1280 × 768 | 555 | 21,29 / 24,49 / 26,39 | 0,0 % / 0,0 % / 0,0 % | 138,7 |
| Regular, kabina | 70 % | 1120 × 672 | 572 | 20,75 / 23,41 / 26,02 | 0,0 % / 0,0 % / 0,0 % | 134,9 |

V produkčním profilu se nadhled A7 vykresluje s pozemními stíny a bez dynamického slunečního stínu. V kabině byl dynamický stín zapnutý. V každém pohledu se režim stínů mezi rameny shodoval. Kabina sleduje jiný výřez scény, její výsledky tedy slouží ke srovnání měřítek v kabině. Doplňkový běh 80 % v nadhledu měl jeden snímek 69,24 ms při vypnutém guardu. Příčinu tohoto jednotlivého výkyvu jsme neizolovali.


## Frame guard v běžném světě

S produkčním rozpočtem 40 ms a zapnutým frame guardem zůstaly oba pohledy po celých 48 s na 100 %. Po úvodních 5 s měl nadhled P95 35,51 ms (2 z 1505 snímků nad 40 ms) a kabina 32,02 ms (7 z 1673). Tato série potvrzuje, že guard běžný záběr zbytečně nezměkčuje. V regular žádná změna velikosti nenastala.


## Scéna Character Art VI

`a7res` používá rozestavení `a7wish_live` z VII-B, tedy 5 lidí a 3 zvířata viditelné v záběru, 48 postav a 56 cargo v celém světě a 13 vozidel. Doprava se před každým ramenem vrací na stejný výchozí stav. Ve třech 18s ramenech po 5 s zahřátí ujela 230–258 m a produkční obnova přání proběhla 42–43krát. Chůze má vypnutou 3D animaci, pohled i politika stínů sondy jsou shodné. Tato sonda zachovává MSAA 2× a požadavek na vypnutý VSync z Character Art VI. A/B se vyhodnocuje uvnitř jedné scény. Běžný profil a sonda davu mají odlišné nastavení vykreslení a komponování UI.

V krátkém potvrzení s 36 postavami v záběru (24 lidí + 12 zvířat) byly animovány obě skupiny. Limit držel 16 a závěrečný vzorek měl 6 lidí a 10 zvířat s aktivní animací. Časy reflektují běžící animace po zahřátí shaderů.

| Scéna | Měřítko | 3D px | P50 / P95 / P99 (ms) | >33,3 / >40 / >50 ms | Paměť rendereru (MiB) |
|---|---:|---:|---:|---:|---:|
| Smíšený dav 5 + 3, statické modely | 100 % | 1280 × 768 | 38,12 / 46,79 / 52,23 | 87,7 % / 27,8 % / 2,1 % | 121,8 |
| Smíšený dav 5 + 3, statické modely | 85 % | 1088 × 653 | 32,74 / 40,88 / 44,29 | 42,7 % / 7,9 % / 0,2 % | 119,9 |
| Smíšený dav 5 + 3, statické modely | 80 % | 1024 × 614 | 31,05 / 38,33 / 43,95 | 30,2 % / 2,9 % / 0,3 % | 119,2 |
| Smíšený dav 5 + 3, statické modely | 70 % | 896 × 538 | 28,30 / 32,33 / 36,40 | 4,0 % / 0,0 % / 0,0 % | 118,1 |
| Smíšený dav 24 + 12, statické modely | 100 % | 1280 × 768 | 46,61 / 55,56 / 63,20 | 95,8 % / 87,4 % / 19,1 % | 122,5 |
| Smíšený dav 24 + 12, animace 16 | 100 % | 1280 × 768 | 47,96 / 54,24 / 56,22 | 100,0 % / 91,0 % / 22,3 % | 122,8 |
| Smíšený dav 24 + 12, animace 16 | 80 % | 1024 × 614 | 40,05 / 46,01 / 49,62 | 94,8 % / 51,0 % / 0,4 % | 119,5 |
| Smíšený dav 24 + 12, animace 16 | 70 % | 896 × 538 | 37,36 / 42,90 / 45,15 | 88,3 % / 14,7 % / 0,0 % | 119,0 |

100 % ve scéně 5 + 3 reprodukovalo VII-B (P95 46,79 ms vůči 46,66–46,89 ms). 85 % zůstalo těsně nad 40 ms a proto následovalo samostatné cílené měření 80 %. To dosáhlo P95 38,33 ms. Z 36 viditelných postav se při animacích obou skupin a limitu 16 držel P95 při 80 % o 8,23 ms níže než při 100 %. Při 70 % byl níže o 11,35 ms. I při 70 % byl P95 ve scéně s plným davem nad 40 ms. Mezi sériemi nebyla změněna kamera, definice stínů, animací ani konfigurace dopravy. Šlo o krátká měření na jediném zařízení, sadu 80 % jsme spustili samostatně až po hlavní sérii.

## Frame guard při zátěži

Sonda v davu 36 postav předávala naměřené rámcové časy stejné třídě `FrameGuard` s rozpočtem 40 ms a skutečně měnila fyzický SubViewport. Při 7,22 s snížila 100 → 85 %, při 12,49 s 85 → 70 %. První dokončený snímek po změně měl 87,78 ms a 71,32 ms. Okolní snímky v každém případě byly výrazně kratší. To je důkaz souvislosti obou přepnutí se zásekem v této sondě. Vzorek dvou přepnutí neodděluje samotnou alokaci od ovladače, obsluhy sondy a rendereru. Ustálený úsek na 70 % po 1,5 s měl P95 42,21 ms (295 snímků). Politika regulace pro běžný svět odpovídá cíli uchovat ostrost. V zátěži reálně pomáhá, přechod je však skokový a krátce zhorší plynulost. Pohybový test subjektivní rušivosti změny ostrosti jsem neprováděl.

## Výtvarné srovnání

Všech 12 dodaných PNG jsou originály z displeje 2000 × 1200 px, bez převzorkování či doostření. Nadhled zahrnuje vegetaci, koleje, úzké závory a hrany střech. V kabině jsou dobře vidět pražce, tunel, zábradlí a stíny. V detailu je stejné postavení kamery i budov, polohy chodících postav a vozidel se při zachycení mírně liší. Stíny a modely zůstávají v každém páru stejné. V regular je vidět plné UI. Sonda davu zobrazuje samostatný 3D pohled. Měřítko nemění raster 2D mapy ani UI.


## Doporučení po výtvarném posouzení

1. **Nadhled A7 na 80 %, kabina na 100 %.** 80 % je nejvyšší z ověřených měřítek pod 40 ms ve scéně 5 + 3. Pro běžný nadhled je i 100 % plynulé a nabízí ostřejší vegetaci a tenké hrany. Kabina už při 100 % zvládla P95 30,54 ms a z většího bufferu těží zábradlí, pražce i hrany tunelu.
2. **Ponechat stávající frame guard pro delší zátěž.** Použít jeho současnou prodlevu a hysterezi. V běžných scénách zbytečně nepřepínal. Po případném zavedení 80 % počítat jeho dolní mez vůči dnešnímu 100% základu, aby výchozí faktor neposunul nouzový stupeň až na 56 %. Záměrně nevyvolávat změny ostrosti při krátkých špičkách.
3. **70 % použít jako nouzové minimum.** Základní tvary, stíny a barvy zůstávají čitelné. Tenké koleje, vegetace a obrysy jsou měkčí a vykazují výraznější schody než při 85–100 %. V nejtěžším animovaném vzorku snížilo 70 % podíl snímků nad 40 ms z 91,0 % na 14,7 %. 80 % drželo ostřejší obraz s podílem 51,0 % nad 40 ms. Scéna s 36 viditelnými postavami díky škálování získá rezervu, ale ani 70 % v této zátěži nezaručuje P95 do 40 ms.

## Opakování

`<A7>` je explicitní ADB identifikátor jediného Galaxy Tab A7. Pro pevnou sérii opakuj první příkaz s `-HitchViewportScale 0.85`, `0.80` a `0.70` se stejným `-Apk` a `-ReuseInstalled`. Pro běžný guard použij `-FrameGuard on -MeasureSeconds 48` bez pevného škálování.

~~~powershell
tools/experiment-3d-android.ps1 -Device <A7> -KeepInstalled -Fixture regular -Profile hitch_gameplay `
    -FrameGuard off -HitchNoProbes -HitchWalkLimit 0 -HitchViews both `
    -MeasureSeconds 17 -SteadyFromSeconds 5 -HitchViewportScale 1
tools/character-walk-android.ps1 -Device <A7> -KeepInstalled -WalkMode a7res
tools/character-walk-android.ps1 -Device <A7> -KeepInstalled -WalkMode a7res80
~~~

Podklady v dočasných adresářích sond zahrnují `results.json`, `hitch_gameplay-hitch-*.json`, původní logy, guard JSONL a PNG. Celý testovací profil Full se pro změny omezené na experimenty a nástroje nespouštěl.

Ověření sondy zahrnulo kontrolu GDScriptu po importu, parsování PowerShellu, 106 kontrol Android wrapperů a běhy na A7. Produkční soubory se proti `f778a23` neliší.
