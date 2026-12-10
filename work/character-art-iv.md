# Character Art IV – pilot a finální varianta C

Datum: 2026-12-10
Větev: `experiment/character-art-iv-animals` (výchozí revize `88e0806`, release 0.33.0)
Stav: **Hotovo, začleněno do `main` 2026-12-10 (vydání 0.34.0).** Ověření C proběhlo na Galaxy Tab A7. Moto G73 zůstává neověřený.

## IV-C úklid

- Vykreslování všech pěti druhů používá finální C ve všech profilech. Odstranili jsme experimentální přepínače, modely O/A/B, zvířecí kotvu zvednutou o 0,04 m a svislou kameru varianty O. Kotvy zvířat sledují povrch opory nebo sedadlo. Kamera používá skutečnou polohu očí. Režim bez vzdálenostního LOD sdílí šablonu LOD 0.
- Cache drží jednu šablonu na druh a úroveň a uvolňuje ji při změně světa. Porovnání před a po proti `cf6108e` našlo shodná pole všech 15 zvířecích sítí a polohy očí. Shodují se také 114 šablon lidí (včetně vánočních čepic) a 3 šablony Sněhošlápka. Počty trojúhelníků C zůstávají v tabulce IV-B.
- `tools/character-art-iv.ps1` vykreslí ověřovací desku ze skutečného `Main`. `-Only 2d` vytváří desku 2D portrétů a `-Measure` změří rozpočty všech 15 sítí bez okna. Výstupy jdou do dočasného adresáře. [Deska z Main](character-art-iv/final-verify.jpg) má opravené české popisky a potvrzuje opory, jízdu i LOD.
- Benchmark zachovává `-AnimalCrowd`, `animal_eye`, `BENCH_3D_MEM`, zahřátí stínu z `experiments/view3d/animal_prewarm.gd` i `-KeepInstalled`. Starší popisy variant, přepínání stylu a A/B metodiky níže se vztahují k archivní revizi. Hotové rendery a data zůstávají dostupné. [Archiv O/A/B/C (3881dd8)](https://github.com/radimdvorak/vlacky/tree/archive/character-art-iv-variants)
- Ověření úklidu na PC prošlo s 2 392 kontrolami v sadě `view`, 3 091 kontrolami v profilu `Play` a 30 kontrolami opor na desce z `Main`. Krátký benchmark fixtury `stress` na RTX 4060 Laptop GPU v rendereru Compatibility zaznamenal P95 celého snímku 11,24 ms v `near` a 10,88 ms v `animal_eye` v osmivteřinových oknech. Auta i vlaky v obou případech jely a log zapsal paměť obou pohledů.

## IV-B – finální varianta C (2026-12-10)

- **Herní profil v IV-B:** výchozí byl C; všech pět druhů (králíček, kočička, pejsek, želva, srnka) jde přes `ModelLOD.character()` a společnou cache šablon. Jedna sloučená plocha, jeden sdílený neprůhledný `view.vertex_material()`, instance sdílejí mesh i materiál. Diagnostické profily zůstávají na stylu 0.
- **Styl 0 = O:** králíček přesně 2 184 / 560 / 96 trojúhelníků, kočka, pes, želva a srnka starou `actors.payload` cestou. A/B se dál nerozšiřují; jsou jen pro srovnání.
- **Trojúhelníky C (LOD 0 / 1 / 2):**

| Druh | LOD 0 | LOD 1 | LOD 2 | AABB LOD 0 (d × v × š) |
|---|---:|---:|---:|---|
| králíček | 2 106 | 414 | 74 | 0,354 × 0,628 × 0,393 |
| kočička | 2 294 | 430 | 98 | 0,528 × 0,523 × 0,208 |
| pejsek | 2 190 | 442 | 98 | 0,505 × 0,390 × 0,284 |
| želva | 1 138 | 474 | 90 | 0,526 × 0,190 × 0,296 |
| srnka | 1 978 | 452 | 100 | 0,522 × 0,562 × 0,232 |

  Rozpočty 2 500 / 500 / 100 prošly; LOD 1 je nejvýš 474. LOD 2 drží uši, ocasy, krunýř a siluetu, obličej nemá. Kočka, pes a srnka stojí v LOD 2 na tupých kvádřících napojených do těla; želva má v LOD 2 dva nízké tupé skluzavé kvádříky místo špičatých ploutví.
- **Zem a sedadla:** zvířata C stojí na `y = 0` a přebírají výšku lávky, prken, mola nebo nástupiště. Človíček, Sněhošlápek a zvířata O mají na volné zemi historických 0,04 m. Sedící králíček je široký 0,393 m. Měřítko zmenší jeho šířku na 0,255 m v autobuse, 0,129 m v autě a 0,244 m v loďce.
- **Kamera z očí:** používá souřadnice malovaných očí C v transformaci postavičky. Vlastní model je skrytý vrstvou i po přepnutí LOD.

| Druh | Oko C vpředu (m) | Oko C nad nohama (m) | Výška kamery O (m) |
|---|---:|---:|---|
| králíček | 0,214 | 0,358 | 0,38 |
| kočička | 0,228 | 0,338 | 0,30 |
| pejsek | 0,259 | 0,293 | 0,30 |
| želva | 0,269 | 0,128 | 0,20 |
| srnka | 0,278 | 0,408 | 0,38 |

- **Vzhled:** králíčkovy uši jsou v C kulatější v bočním profilu, tváře ztlumené na polovinu mezi B a C; kočka má světlý čumáček, proužky a oblouk ocasu vychýlený do strany, aby byl vidět i zezadu; pes zůstává baculatý se svěšenýma ušima a čitelnějším nosem. Želva má nízký olivový krunýř se sedmi malovanými šupinami a tmavým okrajem, čitelnými i v LOD 1; v LOD 2 zůstává oblý krunýř s hlavou. Srnka má menší hlavu, štíhlý krk šikmo vpřed, protáhlý světlý čumáček, velké špičaté oušky se světlým vnitřkem, kýty, tmavá kopýtka, kratší nohy, krémové skvrny a světlý ocásek; bez parohů.
- **Rendery:** [final-contact.jpg](character-art-iv/final-contact.jpg), [final-lineup.jpg](character-art-iv/final-lineup.jpg), [final-game.jpg](character-art-iv/final-game.jpg), [final-vehicles.jpg](character-art-iv/final-vehicles.jpg), [final-eyes.jpg](character-art-iv/final-eyes.jpg), [final-lod.jpg](character-art-iv/final-lod.jpg), [final-2d.jpg](character-art-iv/final-2d.jpg). Všechny 3D desky mají `view.model_lod_enabled = true`. `final-game` zachycuje běžný vyšší nadhled ve světle hry (léto v zahradě a zimu u domku). Obnovená deska `final-vehicles` ukazuje všech pět druhů, průhlednou karoserii v autě a autobusu i dva králíčky vedle sebe v loďce.
- **Ověření:** `-Suite view` 2 503 kontrol, `-Profile UI` 3 730, `-Profile Play` 3 091; `-Measure` exit 0. `Full` až při závěrečném review podle zadání.

### První PC A/B před opravami review (2026-12-10)

Archivní PC benchmark s fixturou `stress`, přepínáním stylu a pětisekundovým oknem, pořadí A, B, B, A; stejné rozlišení 1280×720, reálné snímky s běžným zpracováním. Styl 0 = O, styl 3 = finální C. Svět obsahuje človíčky, všech pět druhů zvířat a rozjetou dopravu; ujetá vzdálenost v každém běhu byla 8 780–8 921 jednotek auta a 2 360–2 387 vlaku, takže doprava skutečně jela.

| Pohled | O průměr | O P95 | C průměr | C P95 | Δ P95 |
|---|---:|---:|---:|---:|---:|
| mapa | 8,36 | 8,86 | 8,36 | 8,80 | −0,06 |
| blízký nadhled | 9,63 | 10,50 | 9,79 | 10,65 | +0,15 |
| kabina | 9,52 | 10,80 | 9,50 | 10,77 | −0,03 |
| řidič | 10,17 | 11,30 | 10,61 | 11,38 | +0,09 |
| dav na nástupišti | 10,45 | 11,50 | 10,42 | 11,79 | +0,29 |

Hodnoty jsou průměr dvou běhů (A1/A2 a B1/B2) v ms; P95 celého snímku. Vše je hluboko pod limitem PC 33,3 ms; rozdíly jsou v šumu běhů. Nejvyšší jednotlivé P95 bylo 12,01 ms (C, dav). Plná data: [character-art-iv-b-pc-2026-12-10.json](benchmarks/character-art-iv-b-pc-2026-12-10.json).

- **Stavba šablon:** první zobrazení světa 471–529 ms (`geometry_build_ms`, celý svět včetně lidí, zvířat a šablon). Samotné šablony C při `-Measure`: králíček 3,79, kočka 4,10, pes 4,01, želva 2,82, srnka 3,64 ms, celkem 18,35 ms; produkční králíček O 2,64 ms.
- **Původní čas přepnutí stylu za běhu** zahrnoval první synchronizaci davu. Nový výsledek je v části [Review IV-B](#review-iv-b).
- **Zařízení:** `C:\Users\drad\AppData\Local\Android\Sdk\platform-tools\adb.exe devices` vrátil 0 připojených zařízení, proto se na Tab A7 ani Moto G73 neměřilo.

Příkazy pro reprodukci O/C na Androidu jsou součástí [archivní revize](https://github.com/radimdvorak/vlacky/blob/3881dd8/work/character-art-iv.md). Pro měření používej `-KeepInstalled` a cílové `-Device <id>`. Limit P95 celého snímku je na Galaxy Tab A7 40 ms a na Moto G73 33,3 ms.

## Review IV-B

- Setter zneplatní vzhled jen pěti zvířecích druhů. LOD používá nominální výšku z uzlu a u zvířat vybírá přímo z jeho tří hotových šablon. Běžná synchronizace hotových objektů nepotřebuje kontrolu stylu.
- Cache drží šablony aktuálního dřevěného stylu a uvolní je při změně stylu nebo světa. Šablona přebírá hotový mesh a materiál z `AnimalModel.build()`.
- DTO předává výšku povrchu lávky, prken, mola nebo nástupiště přímo. Test staví skutečnou infrastrukturu a porovnává výšku nohou modelu a kotvy kamery u králíka, člověka a Sněhošlápka.
- V loďce zvířata C používají měřítko sedadla 0,62 a stojí na povrchu lavice, takže je vidět i nízká želva. Králík v autě má měřítko 0,78 kvůli uším pod střechou, delší druhy 0,70, aby se dvojice vešly. Test porovnává transformované AABB dvojice stejného druhu pro všech pět zvířat v loďce, autě, autobusu a dvojici vagonů ve všech třech úrovních LOD a kontroluje vůli pod střechou i výšku na lavici.
- Kamera C přenáší souřadnice očí v měřítku modelu a respektuje náklon sedadla. Test porovnává kameru s očima kočky v pohybujícím se autě a autobusu s náklonem, sleduje králíka ve vlaku a ověřuje skrytí modelu. Styl O používá původní svislou výšku kamery bez posunu vpřed a kotvu 0,04 m na volné zemi.
- Benchmark synchronizuje výchozí styl a před spuštěním časovače ověří všech pět zvířat na nástupišti. Kontroluje i modely po výměně. Report zapisuje skutečně použitý styl i při výchozím nastavení.
- Test sedadel opakuje dvojici stejného druhu pro všech pět zvířat; delší druhy mají v úzké kabině auta měřítko 0,70, vagon, autobus a loď zůstávají beze změny. Test hlídá i jednotkové měřítko transformace vozidel.

Cílené ověření oprav prošlo s 2 648 kontrolami v sadě `view` a 3 091 kontrolami v profilu `Play`.

### Opakované PC A/B po review

Archivní PC benchmark s fixturou `stress`, přepínáním stylu, pětisekundovým oknem a rendererem Compatibility na RTX 4060 Laptop GPU, 1280 × 720, v pořadí O–C–C–O. Druhý běh C použil výchozí styl herního profilu. Auta ujela 7 889–8 879 jednotek světa a vlak 2 358–2 379. [Výsledky jednotlivých běhů](benchmarks/character-art-iv-b-review-pc-2026-12-10.json)

| Pohled | O průměr (ms) | O P95 (ms) | C průměr (ms) | C P95 (ms) |
|---|---:|---:|---:|---:|
| mapa | 8,35 | 8,71 | 8,36 | 9,01 |
| blízký nadhled | 9,76 | 10,76 | 10,41 | 10,60 |
| kabina | 9,56 | 10,81 | 9,56 | 10,62 |
| řidič | 10,17 | 11,26 | 10,07 | 11,13 |
| dav na nástupišti | 10,29 | 12,08 | 10,01 | 11,57 |

Tabulka uvádí průměry z dvojic běhů. Nejvyšší jednotlivé P95 bylo 12,18 ms u O a 11,82 ms u C, pod limitem PC 33,3 ms. V blízkém nadhledu druhého běhu C trval jeden snímek 522,46 ms, z toho 514,82 ms ve vykreslovací fázi. Příčina špičky je vysvětlená v následující podsekci.

Výměna stylu se synchronizací trvala **20,29 a 21,38 ms pro O → C** a **9,63 a 10,23 ms pro C → O**. Čas zahrnuje vytvoření šablon cílového stylu a výměnu uzlů po synchronizovaném výchozím stavu. Na Tab A7 a Moto G73 se v tomto kole neměřilo.

### Měření první stínové atlasové špičky (jen benchmark)

Příčina není formát zvířecího meshe. Zvířata C mají stejný formát jako človíček i produkční králíček (`0x80000100F`, pole vertex/normal/tangent/color/index) a stejný `view.vertex_material()`; všech 15 šablon je v jedné cache a `Character.animal_levels` drží jen odkazy, ne duplicitní buffery. Špička je **první frame, který skutečně kreslí stíny postaviček**: v tu chvíli vzniká směrový stínový atlas. Trace ukázal skok `RENDERING_INFO_TEXTURE_MEM_USED` z 36,1 na 67,9 MB (+31,8 MB), buffer memory naopak klesla a pipeline compilations zůstaly 0. Stejný +32 MB skok se objevil i u O, když první stínový frame spadl do měřeného okna; u C jen častěji vyšel do hry kvůli jinému časování prvního viditelného zvířete/figurky.

Měření: první stínový frame zahřívá jen benchmark přes `experiments/view3d/animal_prewarm.gd` (sonda se `SHADOW_CASTING_SETTING_SHADOWS_ONLY`, jen při `sun.shadow_enabled`), před měřeným oknem pro `near`/`crowd`. Produkce se nemění: první stínový frame je starší chyba i ve stylu O a na A7/G73 se musí řešit zvlášť s ohledem na stínové masky a opakované zapnutí stínu. Samostatný bod je v [PLAN.md](../PLAN.md).

Po zahřátí v benchmarku, přesně `-Benchmark -Fixture stress -PeopleOnly -PeopleViews near -AnimalCrowd -MeasureSeconds 8 -RenderingMethod gl_compatibility`, pořadí A, B, B, A:

| Běh | Styl | Max (ms) | P95 (ms) | Průměr (ms) | Video (MB) | Stavba (ms) |
|---|---|---:|---:|---:|---:|---:|
| A1 | O | 11,47 | 9,68 | 8,69 | 104,1 | 441,2 |
| B1 | C | 18,17 | 11,16 | 9,47 | 106,3 | 491,1 |
| B2 | C | 11,75 | 9,93 | 8,90 | 104,2 | 511,9 |
| A2 | O | 16,84 | 10,40 | 9,39 | 106,2 | 469,9 |

Auta ujela 14 216–14 460 jednotek a vlaky 2 694–2 707. Nejhorší frame C (18,17 ms) je srovnatelný s O (16,84 ms); P95 C 11,16/9,93 ms proti O 9,68/10,40 ms a průměr 8,90–9,47 ms proti 8,69–9,39 ms. Video paměť po zahřátí v benchmarku skončila u obou stylů na 104–106 MB; před opravou bylo C 505–522 ms a 136–142 MB. Zvířecí buffery to nejsou – před opravou byl skok textury +31,8 MB a buffer memory naopak klesla. Data: [character-art-iv-b-perf-fix-pc-2026-12-10.json](benchmarks/character-art-iv-b-perf-fix-pc-2026-12-10.json).

Po opravě: `-Suite view` 2 648 kontrol, `-Profile Play` 3 091, `-Profile Full` 7 867, vše 0 selhání.

## IV-C – finální ověření v reálném Main (2026-12-10)

Stav: **finální ověření C všech pěti druhů je hotové.** Vzhled se nemění; jde o poslední průchod reálným `Main`, ověření opor, sedadel, očí a LOD a o A7 O/C měření. Větev `experiment/character-art-iv-animals`, bez push.

- **Deska:** [final-verify.jpg](character-art-iv/final-verify.jpg) – dvanáct skutečných renderů z reálného `Main` v letním herním světle, bez studiového fillu, s `view.model_lod_enabled = true`. Nástroj `tools/character_art_iv_verify.gd` staví svět přes herní API (silnice, potok s lávkou, molo, auto, autobus, loď) a sám ověřuje opory, chůzi, jízdu a LOD; surová PNG zůstávají jen v `%TEMP%\vlacky-character-art-iv\verify`.
- **Matice opor:** 30/30 řádků prošlo (5 druhů × cesta/lávka/molo × stoj/chůze). Stoj i chůze mají `figure_frame.origin.y` přesně na podpoře: cesta 0,000 m, lávka 0,350 m, molo 0,198 m. Model při chůzi správně poskočí o 0,009–0,037 m (hop), ale jeho opěrný rám zůstává na povrchu.
- **Závěry po bodech:**
  1. **Dotyk země:** všech pět druhů C stojí nohama přesně na cestě (`y = 0,000`) a při kameře ve výšce tlapky není vidět plování ani propad; druhý záběr bez slunečního stínu to potvrzuje.
  2. **Chůze po cestě:** všech pět druhů má uprostřed tweenu `is_moving = true` a opěrný rám na `y = 0,000`; králíček je na desce zachycený s celým tělem i cestou pod tlapkami.
  3. **Chůze po lávce:** všech pět druhů má `support_kind = deck` a rám na změřené výšce paluby 0,350 m; srnka je na desce na prknech, ne nad nimi.
  4. **Chůze po molu:** všech pět druhů má `support_kind = pier` a rám na 0,198 m; želva je na desce mola, ne ve vodě.
  5. **Auto – skutečné sklo:** kočička a králíček jsou vidět skutečným sklem produkčního auta; test sedadel pro všech pět druhů v autě, autobusu, vagonu a loďce prošel ve všech LOD bez překryvu a bez proražení střechy.
  6. **Autobus – skutečné sklo:** pejsek a srnka jsou vidět skutečnými okny autobusu; stejný test sedadel platí pro všech pět druhů.
  7. **Pohled z očí při chůzi:** králíček jde po cestě, jeho vlastní model je skrytý a kamera z očí vidí kočičku před sebou; výška i dopředný posun odpovídají malovaným očím C.
  8. **Pohled z očí při jízdě:** králíček sedí v autě, auto během kontroly ujelo 1,01 m a kamera z jeho očí sleduje silnici a provoz před vozidlem.
  9. **LOD 0→1→2 ve skutečné vzdálenosti:** při výšce 540 px a FOV 50 model skutečně přepnul 0→1 mezi 5,8 a 6,2 m a 1→2 mezi 16,7 a 17,1 m; na desce jsou reálné rendery v 4 m (LOD 0), 10 m (LOD 1) a 25 m (LOD 2), u LOD 2 jako skutečný vzdálený obrys.

### A7 O/C – finální měření (2026-12-10)

Měřeno na **Galaxy Tab A7 `R9TR30LB53J`** (`SM-T500`, Adreno 610), benchmark `cz.vlacky.hra.benchmark`, APK z O běhu znovu použité pro C. Fixtura `stress`, profil `gameplay`, `-PeopleOnly -PeopleViews map,near,animal_eye -AnimalCrowd`, okno **30 s**, steady od **10 s**, `-FrameGuard off` a tedy stejné rozlišení **1280×768** v obou stylech. Stíny: mapa zapnuté, `near` a `animal_eye` vypnuté (slabé GPU A7), v O i C shodně. Auta ujela 49 624–51 047 jednotek a vlaky 9 655–9 834, takže doprava skutečně jela.

Celé 30s okno (ms):

| Pohled | Styl | P50 | P95 | P99 | Průměr | main_update | Video paměť start→end |
|---|---|---:|---:|---:|---:|---:|---:|
| mapa | O | 28,026 | 34,419 | 40,026 | 28,323 | 19,615 | 122,1 → 122,5 MB |
| mapa | C | 27,864 | 34,605 | 39,427 | 28,244 | 19,589 | 124,3 → 124,7 MB |
| blízký nadhled | O | 37,514 | 42,361 | 51,480 | 37,395 | 30,644 | 136,3 → 136,7 MB |
| blízký nadhled | C | 36,958 | 41,925 | 49,884 | 36,927 | 30,181 | 138,5 → 139,0 MB |
| oči zvířete | O | 35,667 | 39,647 | 45,399 | 35,336 | 30,418 | 136,3 → 136,7 MB |
| oči zvířete | C | 35,094 | 39,865 | 48,592 | 35,185 | 30,172 | 138,5 → 139,0 MB |

Steady okno od 10 s (ms):

| Pohled | Styl | P50 | P95 | P99 | Průměr | main_update | Video paměť start→end |
|---|---|---:|---:|---:|---:|---:|---:|
| mapa | O | 27,149 | 33,179 | 36,048 | 27,314 | 18,901 | 122,4 → 122,5 MB |
| mapa | C | 27,052 | 33,373 | 36,215 | 27,293 | 18,939 | 124,7 → 124,7 MB |
| blízký nadhled | O | 37,282 | 40,669 | 42,074 | 36,695 | 30,362 | 136,6 → 136,7 MB |
| blízký nadhled | C | 36,657 | 40,592 | 42,648 | 36,226 | 29,818 | 138,9 → 139,0 MB |
| oči zvířete | O | 35,442 | 39,190 | 41,713 | 35,001 | 30,239 | 136,6 → 136,7 MB |
| oči zvířete | C | 34,841 | 38,556 | 40,015 | 34,479 | 29,682 | 138,9 → 139,0 MB |

- **Regrese:** C je v celém okně v šumu O a ve steady okně mírně lepší. Změny P95/P99 ve steady jsou nejvýš +0,57 ms (near P99) a −1,70 ms (animal_eye P99); ABBA se proto nespouštělo. Celkové P99 `animal_eye` je u C o 3,19 ms (+7,0 %) vyšší, ale steady P99 je o 1,70 ms nižší; jde o ocas raného okna, ne o steady regresi.
- **Limit 40 ms:** mapa a `animal_eye` jsou pod limitem (C 34,6 a 39,9 ms P95 v celém okně; 33,4 a 38,6 ms ve steady). `near` zůstává nad limitem v O i C (42,4 / 41,9 ms P95; steady 40,7 / 40,6 ms). Je to známý přejezd `stress` při plném rozlišení, ne regrese Character Art IV; běžná hra používá adaptivní guard.
- **Static memory:** Android v obou stylech vrací 0 (`OS.get_static_memory_usage()` i `Performance.MEMORY_STATIC`), takže `static_mem` je na A7 **nedostupný**; video paměť je platná a je v tabulkách.
- **2D mapa:** [O](character-art-iv/final-map-O.jpg) a [C](character-art-iv/final-map-C.jpg) jsou vizuálně shodné (stejná kresba, jen jiné polohy vozidel); 2D mapa se stylem C nemění. Screenshoty z očí: [O](character-art-iv/final-animal-eye-O.jpg), [C](character-art-iv/final-animal-eye-C.jpg).
- **Benchmark:** přidán jen benchmarkový pohled `animal_eye` (kamera v očích skupiny pěti zvířat na nástupišti) a krátký log `BENCH_3D_MEM` s pamětí celého i steady okna. Produkční kamera ani herní pravidla se nemění. PC kontrola: `tools/experiment-3d.ps1 -Benchmark -Fixture stress -PeopleOnly -PeopleViews map,near,animal_eye -AnimalCrowd` prošla s vynucenou variantou C.
- **Otevřené body:** měřeno jen na A7; Moto G73 nebyl připojen a zůstává mimo. `static_mem` na Androidu chybí. `near` při vypnutém guardu přesahuje 40 ms v obou stylech (baseline). Deska `final-verify.jpg` je PC render skutečného `Main`; A7 dodává mapu a pohled z očí. První stínová atlasová špička zůstává benchmark-only a je samostatně v [PLAN.md](../PLAN.md).

Plná data: [character-art-iv-c-a7-2026-12-10.json](benchmarks/character-art-iv-c-a7-2026-12-10.json).

## Cíl a rozsah

> Inventura, varianty, rizika a doporučení níže popisují stav IV-A před integrací. Aktuální kód popisuje [IV-C úklid](#iv-c-úklid), výsledek měření a finální rendery zachycují IV-B a IV-C výše.

Ověřit, zda králíček, kočička a pejsek mohou vypadat jako hračky ze stejné dílny jako človíček C, a to ve třech výtvarných stupních a se skutečnými LOD. Pilot řeší jen 3D modely těchto tří druhů, přepínač stylu, cache, testy, rendery a tuto studii. Mimo rozsah zůstávají želva, srna, 2D kresba, človíčci, sněhošlápek, simulace, ukládání, animace, kamera, mobilní benchmarky a `Full`.

## Inventura současného stavu

Ověřeno na `88e0806` (jen čtení, `soubor:řádek` platí pro tuto revizi).

- **Skutečná 3D cesta se liší od `character_models.gd`.** `character_models.gd:19` sice posílá všechny druhy mimo člověka a sněhuláka do `_rabbit()`, ale `world_view.gd:2113` (a příprava šablon `:663–676`) pouští do `model_lod.character()` jen `person`, `rabbit` a `snowman`. **Kočka, pes, želva a koloušek** jdou přes `_shared_model` do `actors.gd:88–105` `payload()`: stará skládaná figurka (koule tělo a hlava, kvádrové nohy, dvě uši, oči), **bez LOD**, cache `[payload, kind, color]` (`world_view.gd:2337–2372`). Větev `_rabbit` pro ně je mrtvý kód. Želva tam nemá nohy, koloušek nemá skvrny ani světlé břicho, pes má ve 3D `bd9065` místo 2D `d4b184`.
- **2D** (`character_art.gd:41–118`): každý druh má vlastní čelní portrét (~30–38 × 39–52 px) s pevnými barvami. Barva cestujícího se do srsti nepropisuje. Bez ročních období (`tests/christmas_checks.gd:196`).
- **Pohyb a umístění:** společné pro všechny druhy. Chůze `figure_walks.gd:14` (`WALK_SPEED 70`) po chodnících k přání (hřiště, zahrada, dům, loďka, výlet, autobus), sloty zahrady a hřiště, bedýnky s úrodou (`produce_takers.gd:53–70`), vznik nástrojem Cestující (`main.gd:4648`). Druhově odlišný je jen králík: trvalý `_process`, pískání a výskok (`cargo.gd:35, 120, 231–240, 471`) a zdravení vlaku z louky (`waiting_invitations.gd:39`).
- **Ukládání:** jen řetězec `character`. `look` je jen u osoby (`entity_state.gd:127–155`). Migrace starého `animal` na králíka (`world_store.gd:535–543`). Výměna modelu nepotřebuje nové ukládané pole.
- **Vozidla:** všechny druhy mohou cestovat vagonem, autem, autobusem i loďkou. Usazení je laděné na osobu (0,566 m): 3D vagon 0,63, bus 0,38, auto 0,105 a měřítko 0,85. Starý králík (0,67 m) se v autobuse dotýká stropu (vizuálně neověřeno). Ve 2D je pasažér v loďce zmenšený na 0,62 (`cargo.gd:447–452`), ve 3D je v plné velikosti.
- **Kamera:** sledování i pohled z očí fungují pro všechny druhy (`view_mode.gd:428–433`). Oko je `origin + UP` krát výška očí (`view_mode.gd:111, 681–684`; králík a koloušek 0,38, kočka a pes 0,30, želva 0,20) **bez dopředného posunu**, takže dnes leží v těle asi 17 cm za hlavou. Vlastní model je v pohledu z očí skrytý vrstvou, proto to není vidět.
- **LOD a cache:** králík má klíč `[kind, WHITE, lod, cap, silhouette]` a tři šablony sdílené všemi králíky (`model_lod.gd:152–207`). Prahy jsou 70/25 px s hysterezí 15 % a kontrolou každých 250 ms. `release_world_cache()` (`model_lod.gd:276–284`) při změně `WorldState.generation` uvolní jen osoby. `_model_meshes` pro staré figurky je neomezená a klíčovaná i barvou, i když ji zvířata ignorují.
- **2D během 3D:** O1 (`cargo.gd:463`) vynechává kresbu všech postaviček včetně zvířat, takže se ve 3D 2D portrét nekreslí. O2 (cache trojúhelníků) je jen pro osoby s `look > 0`. Zvířecí portrét je levný a jeho potřebnost je nezměřená, proto zatím bez akce.
- **Testy, které se zvířat týkají:** `character_lod_checks.gd:66, 133`, `view_test.gd:420–492, 1102, 1161, 1183, 1279`, `advanced_play_test.gd:680–752`, `play_traffic_test.gd:1149–1213`, `world_store_test.gd:279–291`.

**Důsledky pro IV-B:** whitelisty ve `world_view.gd` a výškovou tabulku v `model_lod.gd` je potřeba rozšířit na všech pět druhů. Výšku očí a dopředný posun nastavit podle skutečných očí. Ověřit usazení ve vozidlech (sedící králík je širší) a kotvu 0,04 m nad zemí. Při té příležitosti sjednotit barvy 2D a 3D a uvolňovat zvířecí šablony při resetu.

## Varianty

- **O – produkce.** Králík je `character_models.gd` `_rabbit()` s LOD 0/1/2 (2 184 / 560 / 96 trojúhelníků). Kočka a pes jdou přes `actors.gd` `payload()`: stará skládaná figurka bez LOD, 768 trojúhelníků, plovoucí uši a kvádrové nohy. Toto je referenční stav, nikoli nový model.
- **A – jednoduchá soustružená dřevěná hračka.** Oblé soustružené tvary, jeden nátěr, tečkové oči a drobný nos. Bez vnitřků uší, proužků, polštářků, tvářiček, úsměvu a bez výrazného stínování. Nejlevnější a nejčitelnější „holá“ hračka.
- **B – ručně malovaná dřevěná hračka.** Teplý nátěr, světlejší čumáček a hruď, růžové vnitřky uší, kočičí proužky na hřbetě a ocase, „M“ na čele, psí tmavší svěšené uši, oči s bílým odleskem, jemné tvářičky, polštářky tlapek a drobný úsměv. Realistické proporce.
- **C – malebnější pohádková hračka.** Větší a kulatější hlava (u králíčka 0,26 m na 0,64 m výšky, tj. ≈ 41 %; u kočky 0,23 m na 0,52 m, ≈ 44 %), větší oči, kratší a baculatější tělo i nohy, delší/u výraznější uši a ocas, silnější tvářičky. Stále hračka, ne karikatura.

Všechny čtyři varianty (O a A/B/C) mají nohy na `y = 0`, směr +X, jeden sloučený mesh, jednu plochu a jednu sdílenou neprůhlednou `view.vertex_material()`; žádné textury, shadery ani průhledné chlupy.

## Barvy

Barvy vycházejí z 2D portrétů (`scripts/character_art.gd`); 3D drží přesnou 2D barvu srsti na prostředním pásu těla a hlavy, stínování je neutrální a teplo dodává až studiový fill produktových tabulí, ne žlutý vertex tint.

| Druh | Srst | Vnitřek uší | Čumáček | Tlapky | Nos | Oči |
|---|---|---|---|---|---|---|
| králíček | `eee0c5` | `e6b6ae` (3D jemnější růžová) | `faf1df` | `faf1df` | `bf8e88` | `4d423b` |
| kočička | `c89462` | `dfb0a8` | `f1dfb9` | `ead0a1` | `a36e67` | `4d423b` |
| pejsek | `d4b184` (dřív 3D `bd9065`) | – | `f1dfbf` | `efd5aa` | `56483e` | `4d423b` |

Kočičí proužky jsou `b47a4e`, psí uši `8e6b51`, kočičí vousky `80634c`. Králíček je znovu čistě krémový: stínování je neutrální a přesná 2D barva `eee0c5` zůstává na prostředním pásu; produktové tabule mají jemný teplý studiový fill, který vrhá jen měkké vyplnění stínu. Scénické záběry a `in-game.jpg` používají skutečné světlo hry.

## Geometrie

Naměřeno `tools/character-art-iv.ps1 -Measure` (headless, měří jen stavbu šablon) na této větvi; plná data jsou v [character-art-iv-geometry-2026-12-10.json](benchmarks/character-art-iv-geometry-2026-12-10.json). Trojúhelníky jsou celého sloučeného meshe, AABB je plná velikost v metrech (délka × výška × šířka), oko je skutečný střed malovaného oka v modelu. `-Measure` vrací nenulový kód při překročení rozpočtu nebo změně produkčního králíka.

| Varianta | Druh | LOD 0 | LOD 1 | LOD 2 | AABB LOD 0 (d × v × š) | Oko (x, y; z ±) |
|---|---:|---:|---:|---:|---|---|
| O | králíček | 2 184 | 560 | 96 | 0,631 × 0,669 × 0,268 | 0,274, 0,390; ±0,065 |
| O | kočička | 768 | – | – | 0,494 × 0,565 × 0,250 | 0,290, 0,380; ±0,060 |
| O | pejsek | 768 | – | – | 0,494 × 0,565 × 0,250 | 0,290, 0,380; ±0,060 |
| A | králíček | 1 488 | 360 | 80 | 0,311 × 0,585 × 0,385 | 0,182, 0,343; ±0,035 |
| A | kočička | 1 516 | 436 | 100 | 0,490 × 0,516 × 0,180 | 0,212, 0,358; ±0,035 |
| A | pejsek | 1 552 | 426 | 100 | 0,467 × 0,385 × 0,245 | 0,238, 0,303; ±0,035 |
| B | králíček | 2 122 | 478 | 80 | 0,330 × 0,587 × 0,378 | 0,182, 0,343; ±0,035 |
| B | kočička | 2 294 | 496 | 100 | 0,495 × 0,516 × 0,178 | 0,212, 0,358; ±0,035 |
| B | pejsek | 2 190 | 486 | 100 | 0,482 × 0,385 × 0,249 | 0,238, 0,303; ±0,035 |
| C | králíček | 2 066 | 478 | 80 | 0,354 × 0,640 × 0,393 | 0,214, 0,358; ±0,035 |
| C | kočička | 2 294 | 496 | 100 | 0,519 × 0,523 × 0,208 | 0,228, 0,338; ±0,035 |
| C | pejsek | 2 190 | 486 | 100 | 0,504 × 0,390 × 0,284 | 0,259, 0,293; ±0,035 |

- **Rozpočty:** LOD 0 ≤ 2 500, LOD 1 ≤ 500, LOD 2 ≤ 100; vše prošlo. LOD 0 je nejvýš 2 294 (B/C kočka), LOD 1 nejvýš 496 (B/C kočka), LOD 2 100 (kočka a pes). Králíček C má LOD 0 2 066, protože kratší tělo ubralo pásy; hlava je větší, ale segmenty stejné.
- **Stabilita:** výška mezi LOD se mění nejvýš o 0,02 m (králíček C 0,640 → 0,620); délka nejvýš o 0,057 m (pejsek B 0,482 → 0,425) a šířka nejvýš o 0,06 m. Test povoluje u zvířátek délku 0,09 a šířku 0,06; LOD 2 záměrně zkracuje čumák a zjednodušuje ocas.
- **Půdorys:** sedící králíček je kratší (0,31–0,35) a širší (0,38–0,39) než stojící O (0,63 × 0,27), protože sedí na zadních. Kočka je štíhlejší a vyšší (0,52), pes nižší a baculatější (0,39); to je výtvarný záměr.
- **Oči:** hodnota pro kameru z očí v IV-B. Původní výšky kamery (`rabbit 0.38`, `cat 0.30`, `dog 0.30`) sedí jen přibližně; nové modely mají oko výš 0,303–0,358 a vpředu 0,18–0,26. Kamera v `view_mode.gd` je `origin + UP * výška` bez dopředného posunu, takže v IV-B je potřeba přidat i dopředný posun na x modelu.
- **Jeden mesh, jedna plocha, jedna plocha materiálu** u všech řádků; `material == view.vertex_material()`; `min_y = 0,0000`.

## Implementace

- Výběr stylu v `RenderOptions` (výchozí O) je instanční volba; `copy()` ji přenáší. Setter v `WorldView` ji jednorázově přečte do cached intu a předá `ModelLOD`; herní smyčka už volby nečte ani neomezuje. Žádná globální mutable proměnná.
- `ModelLOD.mesh()` pro cached styl ≠ 0 pustí králíčka, kočku i psa přes `CharacterModels.build(...)`; klíč cache je `[druh, WHITE, LOD, false, 0.0, styl]`, barva cestujícího se ignoruje. Styl 0 zachovává původní klíč i původní cesty (králík `_rabbit`, kočka/pes `actors.payload`).
- `WorldView` rozšiřuje jen whitelisty a style string (`:animalN`); Uložený styl v `PayloadLook` zajistí přestavbu při přepnutí stylu. V `_sync_payloads` je u stylu 0 jen levné porovnání cached intu, žádné čtení `RenderOptions`. Turtle a deer zůstávají beze změny.
- `ModelLOD.character()` uloží nominální výšku na uzel při vzniku (králík 0,62, kočka 0,50, pes 0,47 m pro styl ≠ 0; původních 0,68 m pro králíka ve stylu 0). `_head` ji jen přečte z metadat; nevolá žádnou stylovou funkci ani nečte volby pro každou LOD postavu.
- `animal_model.gd` je jeden modul s parametry A/B/C, ne tři kopie: společné lathe/ellipsoid/sweep pomocníky, malování do vertex barev, zakulacené nohy s tlapkovými bulby a polštářky, sedící králíček (velké zadní běhy, malé přední tlapky, nakloněné tělo), kočičí proužky, „M“, hruď, psí široký čumák a svěšené uši. B/C LOD 0 používá 36 segmentů a 11 dělení hlavy, 28/9 těla; A 32/10 a 24/8; LOD 1 B/C 14/4 a 10/4, A 12/4 a 9/4; LOD 2 5/4.
- Králíčkův ocas je koule z větší části zapuštěná do zádě: zepředu/z boku nepůsobí jako plovoucí míč, zezadu je vidět světlý oblý cíp. Uši B/C jsou krátké zakřivené čepele s růžovou vnitřní plochou; A má jednoduchý soustružený kužel.
- Studiový fill v capture nástroji je jen pro produktové tabule (teplý, bez stínu), stejný pro O/A/B/C; scény, roční období a `in-game.jpg` používají skutečné světlo hry.

## Rendery

Surová PNG jsou jen v `%TEMP%\vlacky-character-art-iv\raw\`; v repozitáři jsou zmenšené JPG v `work/character-art-iv/`. Všechny 3D záběry mají `view.model_lod_enabled = true`, stejnou kameru a měřítko pro O/A/B/C, léto.

- [contact-O.jpg](character-art-iv/contact-O.jpg) – O, řádky druhy, sloupce pohledy (zepředu, z boku, tříčtvrtě, zezadu, detail obličeje, herní nadhled)
- [contact-A.jpg](character-art-iv/contact-A.jpg) – A, stejná tabule
- [contact-B.jpg](character-art-iv/contact-B.jpg) – B, stejná tabule
- [contact-C.jpg](character-art-iv/contact-C.jpg) – C, stejná tabule
- [lod-compare.jpg](character-art-iv/lod-compare.jpg) – LOD 0/1/2 pro králíčka, kočku a psa ve variantách A/B/C
- [lineup.jpg](character-art-iv/lineup.jpg) – človíček C vedle králíčka, kočky a psa ve všech variantách, stejné měřítko; teplý studiový fill
- [in-game.jpg](character-art-iv/in-game.jpg) – O/A/B/C na stejném chodníku se třemi současnými človíčky, skutečné herní světlo a běžný herní nadhled
- [scenes.jpg](character-art-iv/scenes.jpg) – zvířátka s človíčky na chodníku, u domku, v zahradě
- [seasons.jpg](character-art-iv/seasons.jpg) – jaro, léto, podzim, zima; geometrie i barvy zvířátek se nemění
- [2d-portraits.jpg](character-art-iv/2d-portraits.jpg) – referenční 2D portréty tří druhů

## Testy

- `.\tests\run.ps1 -Suite view`: **2 288 kontrol, 0 selhání, 22,70 s**.
- `.\tests\run.ps1 -Profile UI`: **3 515 kontrol, 0 selhání, 23,57 s** (`world_input` 257, `building` 970, `view` 2 288).
- Nové kontroly v `tests/character_lod_checks.gd`: styl 0 = přesně 2 184/560/96 a stará cesta kočky/psa; pro každý styl × druh × LOD rozpočty, jedna plocha + sdílený materiál, nohy na `y = 0`, barva srsti, stabilní výška/obrys, klesající trojúhelníky, ignorovaná barva cestujícího a shoda středu oka s geometrií očního disku (x, y i z). Přepnutí stylu zachová kotvu i aktuální LOD, každý styl má vlastní šablonu a reset světa zvířecí šablony uvolní.
- Geometrii a časy stavby šablon vypisuje `tools/character-art-iv.ps1 -Measure` (headless, bez okna; nenulový kód při překročení rozpočtu nebo změně produkčního králíka); capture běží přes `tools/character-art-iv.ps1` nebo přímo `godot --path . --script res://tools/character_art_iv_capture.gd -- --out=...`.

## Roční období a LOD

| | Zima | Jaro | Léto | Podzim | LOD |
|---|---|---|---|---|---|
| 3D | stejná geometrie a barvy, render | stejné, render | stejné, render | stejné, render | 0/1/2, render |
| 2D | stejná kresba, náhled | stejná | stejná | stejná | – |

Zvířátka nejsou sezónní objekty; sníh řeší krajina. [seasons.jpg](character-art-iv/seasons.jpg) je skutečný render všech čtyř období. Zimní krémový králíček splývá se sněhem, což je vědomé omezení palety, ne chyba geometrie.

## Rizika a otevřené body

- **Není produkční integrace.** Přepínač je jen experiment; styl ≠ 0 není v žádném herním UI ani v uloženém světě.
- **Přepnutí stylu za běhu** znovu staví payloady. `character()` staví tři LOD synchronně (řádově 2–3 ms na druh, na PC); při přepnutí všech tří druhů může vzniknout jeden delší snímek. Prebuild při stavbě světa pokrývá jen druhy přítomné v daném stylu.
- **Kotva 0,04 m.** Běžný pozemní payload stojí 4 cm nad zemí; u tenkých nohou je to v renderu vidět (chodník, zahrada). Model má nohy na `y = 0`; integrace bude potřebovat druhovou výšku kotvy nebo srovnání s človíčkem.
- **Kamera z očí.** Stávající výšky 0,38/0,30/0,30 neodpovídají novým očím: králík 0,343 (B) / 0,358 (C), kočka 0,358 (B) / 0,338 (C), pes 0,303 (B) / 0,293 (C). V IV-B je potřeba nastavit výšku i dopředný posun; pilot kameru nemění.
- **LOD 1 je těsně pod stropem** (kočka 496/500, pes 486/500, králík 478/500). Další detail už vyžaduje ubrat segmenty jinde.
- **LOD 2 nemá obličej**; druh nese hlava, uši, tělo a ocas. Je to záměr pro vzdálenost, ne portrét.
- **Vozidla.** Výšky jsou nižší než O (králík 0,64 vs 0,669, kočka 0,52 vs 0,565, pes 0,39 vs 0,565), takže strop autobusu/auta se zlepšuje; konkrétní vůle nebyla v tomto pilotu renderem změřena. Sedící králíček je širší (0,39) než O (0,27), což může být těsné mezi cestujícími.
- **Výkon na zařízeních** nebyl měřen (mimo rozsah); jde o stejný jeden mesh a jeden draw call na zvíře, ale LOD 0 má 2,1–2,3 k trojúhelníků.
- **Barva králíčka** je krémová; přesná 2D barva `eee0c5` zůstává na prostředním pásu a stínování je neutrální. Teplý nádech produktových tabulí dává studiový fill; pokud bude králík v konkrétní scéně působit šedě, je to věc světla scény, ne modelu.
- **Roční období:** modely se nemění, ověřeno renderem; 2D portrét je jedna kresba pro všechna období.
- **Vánoce, sníh, lidé, želva a srna** nejsou v pilotu měněny.

## Návrh varianty

Doporučuji **C** pro dětskou hru: výrazně větší hlava a oči, kratší baculaté tělo a výrazné uši/ocas působí jako pohádková hračka a dobře ladí s človíčkem C. Cena zůstává rozumná: LOD 0 2,1–2,3 k trojúhelníků, LOD 1 478–496, LOD 2 80–100, jeden mesh a jedna plocha. **B** je konzervativnější volba pro scénu, kde má být hlava blíž realistickým proporcím; **A** je nejlevnější a nejčitelnější holá hračka pro nejmenší nebo pro velké davy. Konečné posouzení vzhledu je na uživateli.

## Review

Nezávislé statické review `88e0806..c5241e6` (Codex Sol 6.2 Medium, jiná rodina modelů než implementace) potvrdilo, že styl 0 zachovává produkční modely, klíče cache i podpisy přestavby. Nálezy byly opraveny v `fe5bba5`:

- **Blokující:** synchronizace každý snímek četla styl a pro každou postavu s LOD četla výběr stylu. Nově se styl načte jednou v setteru.
- **Doporučené:** testy zachování LOD přes přepnutí stylu, odlišných šablon a uvolnění při resetu; shoda oka s geometrií; `-Measure` běží headless a při překročení rozpočtu vrací nenulový kód.

Druhé review oprav se nedělalo, protože jde o pilot s výchozím stylem 0 a `UI` je zelené. Před produkční integrací bude nové review celé změny.

## Doporučení vedoucího

**Doporučuji C jako základ pro všech pět druhů**, s těmito úpravami v IV-B:

- C se nejlépe hodí k človíčkovi C: hlava tvoří asi 40 % výšky, oči mají odlesk, tvářičky a malovaný úsměv (viz `lineup.jpg`). Druhy se dobře rozliší podle siluety: králík sedí, kočka má štíhlé tělo a ocas v oblouku, pes je nízký a baculatý se svěšenýma ušima. Geometricky stojí stejně jako B.
- Tvářičky ztlumit mezi B a C, aby zvířátka nepůsobila karikaturně.
- LOD 1 stáhnout pod ~420 trojúhelníků, aby zbyla rezerva (dnes 478–496/500). Ouška a přední tlapky králíka v LOD 0 jsou stále mírně hranaté.
- Mobilní cena se nezmění řádově: jeden mesh a jedno kreslicí volání na zvíře jako dnes. LOD 0 má ~2,1–2,3 tisíce trojúhelníků (dnes 768 u kočky a psa), ve hře ale převažuje LOD 1 a LOD 2. Ověří se v benchmarku IV-B.

Konečné výtvarné rozhodnutí je na uživateli.

## Soubory

`scripts/view3d/animal_model.gd` (nový), `scripts/view3d/render_options.gd`, `scripts/view3d/character_models.gd`, `scripts/view3d/model_lod.gd`, `scripts/view3d/world_view.gd`, `tests/character_lod_checks.gd`, `tools/character_art_iv_capture.gd`, `tools/character_art_iv_board.gd`, `tools/character_art_iv_2d.gd`, `tools/character-art-iv.ps1`, `work/character-art-iv.md`, `work/character-art-iv/`, `work/benchmarks/character-art-iv-geometry-2026-12-10.json`, `work/INDEX.md`.
