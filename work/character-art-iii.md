# Character Art III – rozmanité vzhledy postaviček

Datum: 2026-12-08
Větev: `experiment/character-art-iii` @ `55f3537` (ponechaná pro budoucí diagnostiku; dříve `exp/cha3-final`, `exp/cha3-perf`, `exp/cha3-cache`, `exp/cha3-art` a `exp/cha3-save`)
Stav: **dokončeno a schváleno, 2026-12-08 začleněno do `main` jedním squash commitem.** Produkce: 18 vzhledů, ukládání a migrace, modelová cache a opravy O1/O2. Regrese D je na Galaxy Tab A7 i Moto G73 odstraněná (C ≈ D). P95 nad 40 ms ve 3D `stress` na A7 platí i pro C a je vedené v `PLAN.md` jako samostatný výkonnostní problém.

## Cíl

Skupiny lidí mají působit pestře a přirozeně, ne jako stejné figurky lišící se jen barvou, a přitom zůstat výtvarně jednotné ve stylu C z Character Art II. Model člověka se proto staví z předem sladěného katalogu **18 vzhledů**; každý vzhled je pevná n-tice účesu, barvy vlasů, pleti, oblečení, obličejového detailu a doplňků. Vzhled 0 je současná C a zůstává beze změny.

Rozsah: 3D model, načítání a ukládání `look`, 2D náhled, deterministická funkce `look_for_seed_v1`, porovnání A/B, renderované montáže, PC čísla, testy a tato studie. Mimo rozsah: nové role a chování, animace, zvířátka, sezónní oblečení, změny výšek a proporcí.

## Katalog vzhledů

Katalog je v `scripts/person_looks.gd`. Pořadí je **append-only**: uložený index se nesmí přečíslovat, nové vzhledy se přidávají jen na konec.

| # | Vzhled / archetyp | Účes | Vlasy | Pleť | Oblečení | Obličej | Doplňky |
|---:|---|---|---|---|---|---|---|
| 0 | C, malovaná hračka | krátký C | hnědá | světlá C | kabátek C | C | – |
| 1 | kluk | pěšinka | světlá | světlá C | svetřík | zvednuté obočí | kšiltovka |
| 2 | děvče | culíky | hnědá | velmi světlá | šaty | C | – |
| 3 | mladý muž | pěšinka | tmavě hnědá | střední | vesta | zvednuté obočí | – |
| 4 | mladá žena | delší vlasy | tmavě hnědá | světlá C | šaty | C | šátek |
| 5 | dědeček | pleš s věncem | stříbrná | světlá C | vesta | knírek | brýle |
| 6 | babička | drdol | stříbrná | velmi světlá | šaty | C | brýle, šátek, zástěra |
| 7 | turista | rozcuchaný | světlá | střední | svetřík | zvednuté obočí | kšiltovka, batůžek |
| 8 | železničář | pěšinka | tmavě hnědá | střední | uniforma | knírek | železničářská čepice |
| 9 | kluk s batohem | krátký C | světlá | velmi světlá | laclové kalhoty | C | batůžek |
| 10 | holčička | culíky | zrzavá | světlá C | svetřík | C | brýle |
| 11 | mladík | rozcuchaný | tmavě hnědá | tmavší | laclové kalhoty | zvednuté obočí | kšiltovka |
| 12 | slečna | delší vlasy | světlá | velmi světlá | šaty | zvednuté obočí | klobouček |
| 13 | strejda | krátký C | zrzavá | střední | kabátek C | knírek | – |
| 14 | teta | drdol | hnědá | světlá C | svetřík | C | šátek |
| 15 | školák | pěšinka | hnědá | tmavší | kabátek C | C | kšiltovka |
| 16 | dívka | delší vlasy | hnědá | střední | laclové kalhoty | C | – |
| 17 | pán | krátký C | stříbrná | tmavší | vesta | plnovous | klobouček |

Pleti: `efc695` (C), `f3d4ae`, `d29b6d`, `9f6a47`. Vlasy: `7a4f33`, `3e2a1d`, `c69254`, `a4542f`, `b9b4ab` (stříbrná, v2 světlejší). Doplňkové barvy jsou z malé tlumené palety (`c9584a`, `3f6f8a`, `d8a441`, `4f7f64`, `7a5c8f`, `efe3c8`, `5b4636`, `2f4f6f`, `b9754f`) a ladí vedle všech pěti `TRAIN_COLORS`. Hlavní plocha oblečení na hrudi zůstává přesně `person_color`; u laclových kalhot je to náprsník, u šatů živůtek, u vesty základ pod vestou.

**Výtvarné doladění v2** (větev `exp/cha3-art`; indexy, jména, váhy ani seed mapa se nemění; look 0 je bitově původní C):

- **Střihy se liší tvarem, ne jen barvou.** Šaty mají áčkovou sukni s rozšířeným lemem (0,138 m do strany), pas se šerpou v doplňkové barvě, krátké rukávy a kulatý límeček; babička navíc zástěru. Svetr je plnější, má žebrovaný lem, manžety, pruhy a rolák. Laclové kalhoty mají náprsník, šle křížené na zádech, kosočtverečnou kapsu, zlaté knoflíky, krémové tričko s krátkým rukávem a ohrnuté nohavice. Vesta má výstřih do V, košili, kravatu, tři knoflíky a kapsičky. Kabátek C zůstává.
- **Železničář** má vlastní uniformu (střih 5): dvouřadé zlaté knoflíky, opasek s přezkou, stojáček, nárameníky a lemování rukávů; čepice s plochým vrškem, tmavou páskou, šňůrou, kšiltem a odznakem.
- **Účesy:** drdol je skutečný 3D drdol s gumičkou (s vánoční čepicí se posune do týla), delší vlasy padají až k ramenům, culíky odstávají do stran s gumičkami. Copánky nebyly prototypované: culíky drží výraznou siluetu zepředu i zezadu a přežijí LOD 1/2, kdežto copy by splývaly s tělem.
- **Starší postavy:** stříbrné vlasy, dědeček pleš s věncem, pán plnovous, výraznější obočí, brýle s tmavšími obroučkami.
- **Obličej:** barva úsměvu podle pleti (tmavší pleť má tmavší rty), tvářičky se k tmavé pleti přimíchají méně; ve 2D odlesk v očích a obočí.
- **2D** kreslí tytéž střihy a účesy zjednodušeně ve stejných barvách.

## Technické řešení

- **Look 0 = původní C.** `person_model.gd` má pro `look == 0` stále původní cestu `_near` / `_far`; produkční cache ji staví stejným kódem přes recept a testy potvrzují bitovou shodu barev i geometrie pro všech 5 paletových barev, jednu barvu mimo paletu, všechny LOD a oba stavy čepice. Golden test modelu C zůstal beze změny čísel (2 224 / 410 / 72 trojúhelníků, s čepicí 2 332 / 470 / 95).
- **Look > 0** staví ze sdílených dílů: účesy (`_hair_shell` s jinou linií vlasů, culíky, drdol, delší prameny), dvoubarevná malba vlasů, pleti, pět střihů oblečení (kabátek, svetřík, laclové kalhoty, šaty, vesta), obličeje (zvednuté obočí, knírek, krátké vousy), brýle a pokrývky. Stále jeden sloučený mesh, jedna plocha, jeden sdílený vertex materiál, žádný nový shader ani kreslicí průchod.
- **Výška a rozměry:** chodidla na `y = 0`, pohled +X, výška těla a hlavy shodná s C. Bez čepice je nejvyšší vzhled 0,5799 m; hranice auta 0,585 m je dodržená (5,1 mm). Drdol je vzadu/na zátylku, culíky níž, kloboučky a čepice ploché.
- **LOD:** LOD 0 a 1 drží oblé tvary, LOD 2 levné tělo, kulatou hlavu s vlasy a nejvýraznější siluetu (sukně, culíky, drdol, delší vlasy, pokrývka). Drobnosti (brýle, knírek, pruhy, kapsička, batůžek) v dálce mizí. Prahy `CHARACTER_NEAR = 70 px`, `CHARACTER_MEDIUM = 25 px` a hystereze jsou beze změny.
- **Vánoční čepice** nahrazuje kšiltovku, klobouček i železničářskou čepici; s žádnou z nich se nekombinuje. Sedí na drdolu i culících ve všech LOD. Pro katalogové looky má LOD 1 čtyřsegmentovou variantu a LOD 2 bez bambule, aby se vešla do rozpočtu; look 0 používá původní čepici.
- **Cache tvaru a barev:** `ModelLOD` staví **jeden tvar** (vrcholy, normály, indexy, trojúhelníky) pro každou kombinaci look × LOD × vánoční čepice, celkem nejvýš 108 tvarů. Ke každému vrcholu si stavba uloží barevný recept `barva = hlavní * mul + add` po kanálech; pevné barvy mají `mul = 0`. Barevná varianta je proto jen nové pole barev a vlastní `ArrayMesh`, ne nová geometrie. `mul/add` vznikají přímo při stavbě, ne dvěma zkušebními barvami; výjimky `base == color` v `_tunic_paint` / `_arm_paint` a `base == trousers` v LOD 2 jsou nahrazené explicitní rolí (`main`, `trousers`) na receptu.
- **Paměť a životnost:** varianty se stavějí líně jen pro skutečně použité look × barvu; strop je `person_variant_limit = 540` (18 looků × 5 barev × 3 LOD × 2 stavy čepice) s LRU uvolněním. Barva z uloženého nebo importovaného světa může být libovolná, proto strop platí i mimo paletu. Uvolněný mesh může dál používat živá `MeshInstance`; z cache zmizí jen odkaz. `WorldState.generation` se zvýší při resetu/novém světě a `WorldView.rebuild()` při změně generace zavolá `ModelLOD.release_world_cache()` (tvarů i variant). Příprava 3D předává `pose.look` do prebuildu, takže studená stavba nekončí synchronním dobarvováním; přepnutí Vánoc staví chybějící tvary po malých dávkách (`prepare_person_shapes`, 2,5 ms na snímek) a postava drží předchozí mesh, dokud nejsou hotové všechny tři LOD jejího looku.
- **Normalizace:** `PersonLooks.normalize()` převádí záporný nebo mimořádný index na 0. Používá se v `Cargo.look`, v klíči `ModelLOD.mesh()` a ve 2D, takže neplatný index nevytvoří druhou šablonu a 2D/3D se nerozejdou.
- **Ukládání a přeprava:** `cargo.look` (výchozí 0) → `PayloadPose.look` → `PayloadLook.look` a styl → model. `look` i `look_counter` se ukládají do světa a do historie Zpět/Znovu; podrobnosti jsou v sekci [Determinismus a ukládání](#determinismus-a-ukladani-implementovano).
- **2D:** `CharacterArt.draw_character(..., look := 0)` kreslí odpovídající pleť, siluetu vlasů, šaty/lacláče/vestu, pokrývku a brýle. Look 0 je původní kresba beze změny.

Soubory: `scripts/person_looks.gd` (katalog, přesunutý z `scripts/view3d/`), `scripts/person_look_assign.gd`, `scripts/view3d/person_model.gd`, `scripts/view3d/character_models.gd`, `scripts/view3d/model_lod.gd`, `scripts/view3d/world_view.gd`, `scripts/world_state.gd`, `scripts/cargo.gd`, `scripts/character_art.gd`, `scripts/view3d/actors.gd`, `tests/character_lod_checks.gd`, `tests/boat_view_checks.gd`, `tools/character_art_iii_capture.gd`, `tools/character_art_iii_2d.gd`.

## Porovnání A a B

**A – omezený katalog hotových vzhledů (zvolený směr).** 18 předem sladěných sad; díly se sdílejí, ale kombinace jsou pevné. Cache je shora omezená: **108 tvarů** (18 looků × 3 LOD × 2 stavy čepice) a **540 barevných variant** (18 × 5 barev × 3 LOD × 2 stavy), s LRU stropem 540 i pro barvy mimo paletu. Naměřeno na PC: 54 tvarů + 270 variant jednoho stavu čepice = **11,52 MB** (z toho ≈ 2,3 MB tvarů a ≈ 9,2 MB variant); oba stavy čepice jsou přibližně dvojnásobek. Stavba tvaru všech tří LOD jednoho looku trvá 5,1–6,7 ms (průměr 5,9 ms), jedna barevná varianta tří LOD ≈ 0,35 ms. Celý katalog 18 × 5 barev × 3 LOD se studenou cache postaví za **136,5 ms**, podruhé za 0,7 ms; plná stavba stejné množství dřív trvala ≈ 500 ms.

**B – volné kombinování vlastností.** 6 účesů × 5 barev vlasů × 4 pleti × 5 oblečení × 4 obličeje × 7 doplňků = **16 800 vzhledů**; s 5 barvami oblečení, 3 LOD a 2 stavy čepice je to 504 000 šablon, tedy při stejném průměru ≈ **20 GB** geometrie. I s omezením na skutečně použité postavy roste cache lineárně s populací: 400 unikátních lidí ≈ 2 400 šablon ≈ 95 MB, 2 000 lidí ≈ 12 000 šablon ≈ 476 MB. Stavba 400 unikátních looků by byla ≈ 2,3 s, 2 000 ≈ 11,6 s jen za šablony. Přibývá riziko divných kombinací (vousy + culíky + klobouček) a horší výtvarná jednota.

**Doporučení:** katalog A sestavený ze sdílených dílů B. Drží výtvarnou jednotu, paměť i čas přípravy a rozšiřuje se přidáním dalšího hotového vzhledu na konec. Volné kombinování by potřebovalo vlastní pool a cap, tedy v podstatě jinou formu katalogu.

## Determinismus a ukládání (implementováno)

`PersonLooks.look_for_seed_v1(seed: int) -> int` je čistá funkce: vlastní 32bitový celočíselný mix (bez globálního RNG a bez `hash()` enginu) a vážený výběr z **zmrazené tabulky v1** (18 looků, váhy 3/2/1). Váhy zvýhodňují všednější vzhledy, konkrétní archetypy jsou vzácnější. Na 5 000 seedech byly zastoupeny všechny looky, minimum 169 (pán) a maximum 572 (děvče). Přidání nového looku na konec katalogu v1 nijak nemění; budoucí rozšíření dostane `look_for_seed_v2` používanou jen pro nově vytvářené postavičky. Test obsahuje pevné vektory (0→13, 1→0, 42→12, 77→16, 123456789→4, −1→7, −77→15), takže změna mapování neprojde potichu.

Pomocný modul `scripts/person_look_assign.gd` drží přiřazení, migraci i referenční přepínač; katalog `person_looks.gd` zůstává jen tabulkou a zmrazenou funkcí.

**Formát světa (VERSION 40 beze změny).** K záznamu nákladu přibyl nepovinný klíč `"look": int`, ale jen u druhu `person`; kdo klíč nezná, ho ignoruje. Svět dostal nepovinný klíč `"look_counter": int`. `VERSION` se nezvyšoval, protože se nemění význam žádného existujícího pole ani není nové pole povinné: starší hra novější save načte a při dalším uložení obě pole zahodí, aktuální hra naopak starý save načte a vzhled doplní migrací. Zvýšení verze by bylo nutné jen při změně významu existujících polí nebo při povinném formátu.

- **Nové postavičky:** při vytvoření osoby `look = look_for_seed_v1(look_counter)` a `look_counter += 1`. Počítadlo je nezávislé na globálním RNG, pořadí kreslení i barvě oblečení; bedny, zvířata a přemisťování jím nehýbou. Po načtení se počítadlo obnoví, takže nová postava pokračuje tam, kde svět skončil.
- **Staré světy bez `look`:** `PersonLookAssign.migrate_look_v1(record, cargo_index)` je čistá funkce uloženého záznamu. Seed skládá druh, barvu oblečení po 8 bitech, pozici kvantovanou na 1/16 světové jednotky, druh rodiče a jeho index/seat (`station`, `train`+`wagon`, `car`+`seat`, `boat`+`seat`, `feature`). Nakonec mixuje index záznamu v poli `cargo`: je to pevná vlastnost souboru, načtení s ní nehýbe, a odliší jinak zcela shodné záznamy (stejná barva, pozice i rodič), které by jinak dostaly stejný vzhled. Výsledek jde přes `look_for_seed_v1`; mapování je zmrazené a případná změna algoritmu dostane `migrate_look_v2`. Při prvním uložení se migrovaný `look` zapíše a dál se už neodvozuje.
- **Chybějící počítadlo:** inicializuje se na počet záznamů `cargo`, takže nové postavy nezačínají stejnou řadou seedů jako migrované. Platné uložené počítadlo se zachová přesně.
- **Neplatný index:** záporný, mimo katalog, neceločíselný nebo nečíselný `look` se při načtení i za běhu mapuje na **0** (`PersonLooks.normalize`); svět se nikdy neodmítne. Poškozené nebo chybějící `look_counter` se nahradí bezpečným počtem záznamů.
- **Zpět/Znovu:** snímek obsahuje `look` u každé osoby i světové počítadlo `look_counter`; `HistoryState.apply` obnoví obojí na stejných uzlech. Nový svět a potvrzený reset začínají počítadlem 0, Zpět vrátí předchozí hodnotu.
- **Přeprava:** `look` je na uzlu `Cargo`, takže nástup a výstup (nástupiště, vagon, auto, autobus, loďka, lavička, hřiště, dům) ani změna barvy oblečení vzhled nemění. Žádná zvláštní větev není potřeba.
- **2D/3D:** obě cesty čtou stejný index; 2D kreslí `CharacterArt.draw_character(..., look)`, 3D posílá `PayloadPose.look`. Neplatný index i referenční režim projdou stejnou normalizací, takže se pohledy nerozejdou.
- **Kopie a serializace:** hra dnes uzly nákladu nekopíruje; `world._cargo.duplicate()` je jen iterace. Ukládání, Zpět/Znovu, import světa z Androidu i šifrované odesílání světa používají stejný `WorldStore.capture`, takže `look` a `look_counter` nesou všechny cesty. Případné budoucí klonování musí přenést i `look`.
- **Referenční přepínač:** statická volba `PersonLookAssign.reference_only` (neukládá se) mapuje při zobrazení všechny osoby na look 0 ve 2D i 3D, včetně cestujících ve vozidlech, na loďkách a `still_person`; uložená data zůstávají beze změny. Zapíná se argumentem příkazové řádky `--character-reference` (např. z `tools/experiment-3d.ps1 -ReferencePeople`), na Androidu políčkem `reference` v request JSON (`tools/experiment-3d-android.ps1 -ReferencePeople`), takže stejné APK střídá C/D/D/C bez přeinstalace. Příklad: `.\tools\experiment-3d-android.ps1 -Device <id> -KeepInstalled -Fixture regular -Profile gameplay -ReferencePeople` a stejný příkaz bez přepínače pro D. `tools/performance_android.ps1` měří 2D syntetickou scénu bez 3D lidí, proto se ho přepínač netýká.
- **Měření migrace** (`tools/look_migration_probe.gd`, světy `regular`/`stress` a umělé řady): očekávaná shoda dvou nezávislých vzhledů podle vah je 49/729 ≈ **6,72 %**. Na nástupišti 256 postav stejné barvy vyšlo 17/255 sousedních shod = **6,67 %**, všech 18 looků zastoupeno. Ve „vagonu“ 64 zcela shodných záznamů (stejná barva, pozice i rodič) dalo s indexem 4/63 = **6,35 %**, bez indexu 63/63 = **100 %**; index v seedu je proto potřeba. Reálné fixtury `regular`/`stress` mají po 12 osobách a 7 vzhledech; s doplněnou herní scénou (`gameplay`) má `regular` 28 osob a 13 vzhledů, `stress` 72 osob a všech 18 vzhledů (nejčastější 11×, nejvzácnější 1×), ve skupinách shodného rodiče 0 ze 4 sousedních shod. Pevné migrační vektory vzorku (barva 0,2/0,7/0,3, pozice 100/200, nástupiště 0): index 0→1, 1→4, 7→17, 42→0.
- **Testy:** `Saving` 459/459 (ukládání, migrace stejného souboru, nezávislost pořadí, neplatné hodnoty, počítadlo, historie, reset, referenční režim), `Cargo` 96/96 (nové postavy dostanou seed 0, 1, 2…, barva a nástup/výstup vzhled nemění) a `view` 1980/1980 (uložený look se dostane do modelu, reference režim včetně lodi, cache a přesnost dobarvení).

## Trojúhelníky a výšky

Sloučený mesh, jedna plocha, sdílený vertex materiál; rozpočty LOD 0 ≤ 2 500, LOD 1 ≤ 500, LOD 2 ≤ 100, vše včetně doplňků a vánoční čepice. Hodnoty po doladění v2 z `tools/character_art_iii_capture.gd --measure`; plná tabulka všech tvarů je v manifestu `work/benchmarks/character-art-iii-v2-2026-12-08.json` (`shapes`), původní prototyp v `work/benchmarks/character-art-iii-2026-12-08.json`.

| # | Vzhled | L0 | L0+čepice | L1 | L1+čepice | L2 | L2+čepice | Max. výška bez čepice |
|---:|---|---:|---:|---:|---:|---:|---:|---:|
| 0 | C | 2 224 | 2 332 | 410 | 470 | 72 | 95 | 0,5799 |
| 1 | kluk | 2 122 | 2 200 | 434 | 450 | 92 | 87 | 0,5750 |
| 2 | děvče | 2 200 | 2 344 | 426 | 482 | 84 | 99 | 0,5723 |
| 3 | mladý muž | 1 965 | 2 094 | 399 | 446 | 72 | 87 | 0,5723 |
| 4 | mladá žena | 2 180 | 2 324 | 414 | 470 | 80 | 95 | 0,5723 |
| 5 | dědeček | 2 062 | 2 206 | 390 | 446 | 72 | 87 | 0,5723 |
| 6 | babička | 2 290 | 2 434 | 437 | 493 | 80 | 95 | 0,5723 |
| 7 | turista | 2 170 | 2 248 | 444 | 460 | 92 | 87 | 0,5750 |
| 8 | železničář | 2 218 | 2 244 | 414 | 430 | 92 | 87 | 0,5780 |
| 9 | kluk s batohem | 2 202 | 2 310 | 436 | 480 | 76 | 91 | 0,5799 |
| 10 | holčička | 2 280 | 2 424 | 414 | 470 | 84 | 99 | 0,5723 |
| 11 | mladík | 2 184 | 2 262 | 454 | 470 | 96 | 91 | 0,5750 |
| 12 | slečna | 2 182 | 2 240 | 442 | 470 | 100 | 95 | 0,5760 |
| 13 | strejda | 2 280 | 2 388 | 390 | 434 | 72 | 87 | 0,5799 |
| 14 | teta | 2 250 | 2 394 | 419 | 475 | 80 | 95 | 0,5723 |
| 15 | školák | 2 246 | 2 324 | 418 | 434 | 92 | 87 | 0,5750 |
| 16 | dívka | 2 190 | 2 334 | 422 | 478 | 84 | 99 | 0,5723 |
| 17 | pán | 2 160 | 2 218 | 418 | 446 | 92 | 87 | 0,5760 |

Maxima: LOD 0 2 290 a s čepicí 2 434 (babička); LOD 1 454 (mladík) a s čepicí 493 (babička); LOD 2 100 (slečna) a s čepicí 99. Vše je v rozpočtu. LOD 2 má někdy s čepicí méně trojúhelníků než bez ní, protože čepice nahradí pokrývku a ztratí bambuli. Úspora pro šaty, culíky a delší vlasy: hrany barevných pásů leží na existujících prstencích profilu, LOD 1 má jednodušší culíky a drdol a pod delšími vlasy nejsou uši.

**Výška a vozidla:** bez čepice je maximum 0,5799 m (looky 0, 9 a 13); železničářská čepice 0,5780 m. Test teď hlídá hranici 0,580 m. S vánoční čepicí 0,7095 m na katalogových lookech a 0,7111 m na looku 0. Vůle nad nejvyšší hlavou, počítaná přes všechny looky, LOD a stavy čepice s měřítkem sedící postavy:

| Vozidlo | Bez čepice | S vánoční čepicí |
|---|---:|---:|
| autobus (měřítko 0,65) | 0,143 m | 0,058 m |
| auto (měřítko 0,357) | 0,005 m | **−0,042 m** |

Nejnižší vůli má vždy look 0, takže záporná hodnota v autě s čepicí je zděděné omezení C, ne novinka katalogu. Vagon a loďka střechu nemají.

## Draw calls, cache, paměť a příprava (PC)

Stejná scéna: nástupiště s 26 postavami (20 na nástupišti, 6 na chodníku), tři vagony, autobus, auto a loďka; simulace zastavená, `model_lod_enabled = true`, 960×720, MSAA 2×, Compatibility/OpenGL na RTX 4060 Laptop. Měřeno v `tools/character_art_iii_capture.gd`; manifest `work/benchmarks/character-art-iii-v2-2026-12-08.json`, starší prototyp `work/benchmarks/character-art-iii-2026-12-08.json`.

**C / P / O.** C je referenční vzhled (všichni look 0 přes `PersonLookAssign.reference_only`), P je první prototyp `5265d61` (čísla z předchozího manifestu), O je tato větev. C a O byly měřeny stejnou scénou a kamerou; P má vlastní starší běh, proto se počty draw calls a primitiv neporovnávají 1:1.

| Varianta | Draw calls | Primitiva | Unikátní meshe | Materiály | Tvary | Varianty | Cache osob | Příprava cold (medián) | Příprava warm (medián) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| C – reference, všichni look 0 | 439 | 165 190 | 14 | 1 | 3 | 15 | 0,64 MB | **60,5 ms** | 18,3 ms |
| P – prototyp `5265d61` | 291 | 144 458 | 35 | 1 | – | 188 | 7,47 MB | **227,3 ms** (1 běh) | – |
| O – optimalizovaná cache | 421 | 179 899 | 44 | 1 | 54 | 117 | 6,29 MB | **174,6 ms** | 18,0 ms |

Draw calls se v této scéně liší (439 vs 421) i mezi dvěma běhy stejné varianty, protože monitor započítává celý snímek včetně stínů a efektů; každá postava ale zůstává jeden mesh s jedním materiálem. V obou případech měla scéna 47 lidí: C jediný unikátní look, O všech 18. Oproti P klesla studená příprava rozmanité scény na PC z 227,3 na 174,6 ms (≈ −23 %); varianta C klesla ze 104,0 na 60,5 ms. Nejde o potvrzený rozdíl pro tablet.

**Růst cache** (simulace, seedované looky, barvy `TRAIN_COLORS`, bez čepice; O):

| Postav | Tvary | Varianty | Geometrie variant | Celá cache osob | Čas stavby |
|---:|---:|---:|---:|---:|---:|
| 10 | 27 | 30 | 1,02 MB | 2,19 MB | 55,8 ms |
| 50 | 54 | 126 | 4,29 MB | 6,63 MB | 125,3 ms |
| 100 | 54 | 189 | 6,43 MB | 8,77 MB | 130,6 ms |
| 200 | 54 | 252 | 8,56 MB | 10,90 MB | 137,8 ms |
| 400 | 54 | 264 | 8,97 MB | 11,31 MB | 139,7 ms |

Tvary saturují na 54 pro jeden stav čepice (18 looků × 3 LOD), varianty na 270. Se dvěma stavy čepice je strop 108 tvarů a 540 variant; LRU drží varianty i pro barvy mimo paletu. Starý P měl při 10/50/200/400 postavách 30/126/252/264 šablon a 1,18/5,00/10,02/10,50 MB.

**Časy a dávkování:**
- Celý katalog 18 looků × 5 barev × 3 LOD se studenou cache: **136,5 ms**, podruhé **0,7 ms**. Dřívější plná stavba jednoho looku ve všech LOD stála 5,5 ms; stejný objem pěti barev by byl ≈ 500 ms.
- Stavba tvaru všech tří LOD jednoho looku: **5,1–6,7 ms** (průměr 5,9 ms). Jedna barevná varianta všech tří LOD: **0,31–0,45 ms** (průměr 0,35 ms), tedy ≈ 0,12 ms na jednu variantu.
- Nejdelší jednotlivý snímek postupné studené přípravy: **28,6 ms** pro C a **27,8 ms** pro O v posledním běhu (mezi běhy kolísá). Delší než 14ms rozpočet je jiná fáze stavby světa, ne jednotlivý tvar; tvary se předávají po jednom.
- Přepnutí Vánoc: C 2 snímky, nejdelší 10,9 ms, celkem 17,1 ms; O 18 snímků, nejdelší **9,0 ms**, celkem 144,4 ms. Chybějící čepicové tvary se stavějí po 2,5 ms na snímek a postava drží předchozí mesh, dokud nejsou hotové všechny tři LOD.
- Opakované načtení šesti různých populací: cache osob 6,29–6,31 MB, procesní statická paměť po prvním cyklu stabilní ≈ 91,9 MB. `WorldState.generation` při resetu/novém světě uvolní tvary i varianty; živé meshe drží vlastní odkaz.

## Rizika produkční fáze

- **Tablet je změřený.** PC čísla ukazují ~23% zlepšení studené přípravy rozmanité scény a ~3,7× rychlejší celý katalog 18 looků × 5 barev × 3 LOD; finální měření na Galaxy Tab A7 a Moto G73 je v [Závěrečném ověření](#závěrečné-ověření-2026-12-08). Přepnutí Vánoc je na PC 18 snímků; na A7 lze čekat víc snímků, ne jeden dlouhý blok.
- **Paměť:** jeden stav čepice ≈ 11,5 MB při plné paletě, oba stavy ≈ 23 MB; strop variant 540 drží i libovolné barvy z importu. Uvolněná varianta se při dalším výskytu postavy staví znovu (~0,12 ms), takže LRU může při extrémně pestrém světě způsobit opakovanou práci.
- **Stavba tvaru je stále drahá:** 5,1–6,7 ms na look ve všech LOD. Studená příprava rozmanité scény 174,6 ms na PC; hlavní zisk je v opakovaných barvách, ne v jednom unikátním looku.
- **Střídání Vánoc:** postavy se mění postupně během ~18 snímků, ne skokem. Pokud bude působit rušivě, další krok je předstihnout přípravu při vstupu do 3D nebo ukázat průběh přípravy.
- **Look 0** je bitově shodný s původní C pro všech 5 paletových barev, jednu barvu mimo paletu, všechny LOD i oba stavy čepice; golden test se nemění. Katalog je přesunutý do `scripts/person_looks.gd`.

## Snímky

**v2 (výtvarné doladění):** surová PNG jsou jen v `%TEMP%\vlacky-character-art-iii-v2\` (`final\` po, `before\` stav 5265d61); v repozitáři jsou zmenšené JPG v `work/character-art-iii/v2/`. Všechny 3D záběry mají `view.model_lod_enabled = true` (kromě záběrů bez LOD) a srovnávané dvojice stejnou kameru.

- [catalogue-front.jpg](character-art-iii/v2/catalogue-front.jpg) – všech 18 vzhledů zepředu, LOD 0
- [catalogue-back.jpg](character-art-iii/v2/catalogue-back.jpg) – tytéž zezadu
- [catalogue-three-quarter.jpg](character-art-iii/v2/catalogue-three-quarter.jpg) – tytéž ze tří čtvrtin
- [details-hair.jpg](character-art-iii/v2/details-hair.jpg) – účesy zepředu a zezadu: culíky, delší vlasy, drdol, pleš, stříbrné vlasy, plnovous
- [details-clothes.jpg](character-art-iii/v2/details-clothes.jpg) – oblečení: svetr, šaty, šaty se zástěrou, vesta, laclové kalhoty, uniforma železničáře, kabátek C
- [before-after-1.jpg](character-art-iii/v2/before-after-1.jpg) – před (5265d61) a po, stejné looky a kamera, část 1
- [before-after-2.jpg](character-art-iii/v2/before-after-2.jpg) – část 2
- [lod-compare-1.jpg](character-art-iii/v2/lod-compare-1.jpg) – LOD 0 / 1 / 2 pro looky 0–8
- [lod-compare-2.jpg](character-art-iii/v2/lod-compare-2.jpg) – LOD 0 / 1 / 2 pro looky 9–17
- [2d-looks.jpg](character-art-iii/v2/2d-looks.jpg) – 2D katalog, pleti a kontrast úsměvu, vánoční čepice ve 2D
- [platform-diverse.jpg](character-art-iii/v2/platform-diverse.jpg) – nástupiště s různorodými postavami
- [figure-eye.jpg](character-art-iii/v2/figure-eye.jpg) – pohled z výšky očí mezi postavami
- [walkway.jpg](character-art-iii/v2/walkway.jpg) – skupina na chodníku
- [play.jpg](character-art-iii/v2/play.jpg) – hřiště a lavička v zahradě
- [vehicles.jpg](character-art-iii/v2/vehicles.jpg) – vagon, autobus, auto, loďka a auto s vánočními čepicemi, s vůlí nad hlavou
- [christmas-details.jpg](character-art-iii/v2/christmas-details.jpg) – vánoční čepice na culících, delších vlasech, drdolu, železničáři a klobouku
- [christmas-grid.jpg](character-art-iii/v2/christmas-grid.jpg) – vánoční čepice na všech 18 lookech v LOD 0, 1, 2 a bez LOD
- [nolod.jpg](character-art-iii/v2/nolod.jpg) – režim `model_lod_enabled = false`
- [winter.jpg](character-art-iii/v2/winter.jpg) – zimní kontrolní záběr

**Původní prototyp:** surová PNG byla v `%TEMP%\vlacky-character-art-iii\raw-final4\`; v repozitáři jsou zmenšené JPG v `work/character-art-iii/`.

- [contact-sheet-front.jpg](character-art-iii/contact-sheet-front.jpg), [contact-sheet-back.jpg](character-art-iii/contact-sheet-back.jpg), [contact-sheet-three-quarter.jpg](character-art-iii/contact-sheet-three-quarter.jpg) – katalog zepředu, zezadu a ze tří čtvrtin
- [details.jpg](character-art-iii/details.jpg), [lod-compare.jpg](character-art-iii/lod-compare.jpg) – detaily a LOD
- [platform-diverse.jpg](character-art-iii/platform-diverse.jpg), [platform-uniform.jpg](character-art-iii/platform-uniform.jpg), [platform-compare.jpg](character-art-iii/platform-compare.jpg), [measure.jpg](character-art-iii/measure.jpg) – rozmanitá scéna vs. samé C
- [walkway.jpg](character-art-iii/walkway.jpg), [figure-eye.jpg](character-art-iii/figure-eye.jpg) – chodník a pohled z očí postavičky
- [vehicles.jpg](character-art-iii/vehicles.jpg), [wagon.jpg](character-art-iii/wagon.jpg), [bus.jpg](character-art-iii/bus.jpg), [car.jpg](character-art-iii/car.jpg), [boat.jpg](character-art-iii/boat.jpg) – vozidla
- [2d-looks.jpg](character-art-iii/2d-looks.jpg), [christmas.jpg](character-art-iii/christmas.jpg), [winter.jpg](character-art-iii/winter.jpg), [nolod.jpg](character-art-iii/nolod.jpg) – 2D, Vánoce, zima a režim bez LOD

## Roční období a LOD

Postavy se podle rozhodnutí z CA II vzhledem s ročním obdobím nemění; sníh řeší prostředí, ne oblečení. Vánoční čepice je samostatný režim.

| | Zima | Jaro | Léto | Podzim | LOD |
|---|---|---|---|---|---|
| 3D | stejná geometrie a barvy, kontrolní render skupiny | stejné, nerenderováno | stejné, všechny záběry | stejné, nerenderováno | 0 / 1 / 2, render |
| 2D | stejná kresba, náhled | stejná | stejná | stejná | – |

## Testy

- `tests/run.ps1 -Profile Full`: **7169 kontrol, 0 selhaných sad, 143,6 s**.
- `tests/run.ps1 -Suite view`: **2020 kontrol, 0 selhání, ~21 s**.
- `tests/run.ps1 -Suite Saving`: **459 kontrol, 0 selhání, 20,3 s**.
- `tests/run.ps1 -Suite Cargo`: **97 kontrol, 0 selhání, ~7 s**.
- `tests/run.ps1 -Suite station_placement`: **47 kontrol, 0 selhání, 3,5 s**.
- `tests/run.ps1 -Suite play_traffic`: **1050 kontrol, 0 selhání, 41,8 s**.
- Golden look 0: stávající test C prošel beze změny čísel. Nové kontroly: rozpočty všech 18 looků ve všech LOD s/bez čepice; jedna plocha a vertex materiál; chodidla na zemi; výška ≤ 0,585 m bez čepice; přesná barva oblečení na hrudi; stabilita výšky a obrysu napříč LOD; shoda dobarveného meshe s plnou stavbou pro 18 looků × 6 barev (5 paletových + jedna mimo paletu) × 3 LOD × 2 stavy čepice – pozice a indexy přesně, barvy ≤ 1/255, look 0 přesně 0; sdílení tvarů mezi barvami a odlišnost variant; nezávislost variant (postavení další barvy nezmění první mesh); počet tvarů vs variant; LRU strop, pořadí, evikce a živý mesh; uvolnění při změně generace světa; přepnutí Vánoc se dočká všech tří cap tvarů; `character_christmas` a `_head`; reference režim mapuje i pasažéra v autě a na loďce na look 0; still_person; `look_for_seed_v1`; normalizace; 2D kresba.

## Review a opravy (2026-12-08)

Nezávislé review Gemini Neon High nad `7c3c25b` potvrdilo několik okrajových cest. Opravené nálezy:

- **Čísla z JSON:** `saved_look`, `restored_counter` i `_whole_number` kontrolují meze a celočíselnost ve `float` **před** `int()`; `1e20`, `1e300`, `null`, `{}`, `[]`, `"5"`, `2.5` a `true` vrací look 0 nebo bezpečný počet cargo. `migrate_look_v1` používá stejně bezpečné škálování barev a pozic, takže nečíselná nebo nekonečná hodnota nespadne.
- **Vánoce v `_head`:** postava má na uzlu `character_christmas`; `_head` ho předává do `mesh()`, takže LOD přepnutí nikdy nepostaví jiný čepicový stav, než jaký je na obrazovce. Při výměně stylu v `_sync_payloads` se zachová `lod_level` starého uzlu, takže postava nepropadne na LOD 2 na 250 ms.
- **Reset a generace:** `ensure_built` i `needs_build` porovnávají `WorldState.generation`; `rebuild` při změně generace uvolní cache a vyčistí `payloads`, `_payload_looks`, `_payload_styles`, `_payload_owners` a `_payload_keys`. `WorldStore.restore` generaci zvyšuje – je to bezpečné, protože restore je vždy náhrada celého světa, ne běžná editace; testy tím pokrývají import i reset.
- **Výběr postav:** `CabPicker.ToyButton` kreslí skutečný `look` (přes `display_look`) a vánoční stav; náhled pokládání ukazuje `look_for_seed_v1(world.look_counter)` bez posunu počítadla.
- **Alokace:** připravenost tvarů drží bitová maska (`look * 3 + lod`) v `_ready_masks`, takže zahřátý `prepare_person_shapes` nealokuje tři pole na osobu a snímek. LRU při limitu ≤ 0 vrací mesh bez uložení, pořadí má korektní inicializaci a `release_world_cache` nuluje hodiny. Klíč varianty se kvantizuje přes `to_html()`, takže šum z JSON nezakládá duplicitní varianty.
- **Drobnosti:** ne-osoba při `apply_cargo` dostane `look = 0`; komentář u `look_counter` už neříká, že Zpět nemůže vrátit vzhled odvolané postavy; 2D `_box` sdílí `StyleBoxFlat` přes cache a pro radius 0 kreslí `draw_rect` (look 0 se nemění, protože jeho rámečky mají radius > 0).

**Dopad na výkon:** za tepla už `prepare_person_shapes` nealokuje `3 × počet osob` polí klíčů na snímek (při 47 lidech dřív 141 polí na `sync`), pouze čte bitovou masku. 2D portrét už nealokuje 7–11 `StyleBoxFlat` na každé kreslení chodící postavy; první kreslení je naplní do statické cache. Draw calls, shadery ani počet meshů na postavu se nemění.

## Otevřené body a co čeká na schválení

1. **A/B na Galaxy Tab A7:** hotové 2026-12-08 na finální revizi `8ba046c` (APK z [Závěrečného ověření](#závěrečné-ověření-2026-12-08)). O1/O2 odstranily regresi D (produkce C ≈ D), regular je v limitu 40 ms. Otevřené zůstává, že `stress` je nad 40 ms i v C (blízký nadhled, kabina, řidič, dav); je to zátěž scény, ne rozmanité vzhledy. Moto G73 i A7 jsou změřené.
2. **Nezávislé review a merge:** review diffu proti cílové větvi, potom merge do `main` až na výslovný pokyn uživatele.
3. **Vánoční čepice v autě:** známé omezení C (clearance −0,041 m) zůstává; nižší varianta pro auto není implementovaná. Non-Christmas vzhledy jsou pod stropem.
4. **Lavička a hřiště:** renderovány nejsou (volitelné); kotvy se nemění.
5. **LOD 2 obličej:** nemá oči ani ústa (zděděné z C), takže zblízka vypadá jako hladká hlava; ve vzdálenosti je to záměr. Pokud bude vadit, je to samostatné rozhodnutí o rozpočtu LOD 2.
6. **2D náhled:** je záměrně jednoduchý; detaily jako knírek a brýle jsou jen náznak. Případný plný redesign 2D není součástí.
7. **Synchronní stavba mimo rozpočet (pre-existing, neopraveno):** `ModelLOD.character()` (`scripts/view3d/model_lod.gd`, smyčka `for lod in 3: mesh(...)`) staví pro novou postavu chybějící tvar a barevné varianty všech tří LOD synchronně, mimo 2,5ms dávkování `prepare_person_shapes`. Volá se z `_sync_payloads` (`scripts/view3d/world_view.gd`, větev `model_lod.character(...)` při vzniku payloadu). Nový look nebo nová barva za běhu tak může stát jeden delší snímek (tvar všech LOD 5,1–6,7 ms na PC). Zjištěno review revize `1322a92`; oprava je samostatný úkol.

## Galaxy Tab A7

> Toto je původní měření bez O1/O2 na revizi `3db2ac3`. Finální měření s opravami na `8ba046c` je v [Závěrečném ověření](#závěrečné-ověření-2026-12-08).

Datum: 2026-12-08. Zařízení `R9TR30LB53J` (Samsung SM-T500, Adreno 610, OpenGL ES 3.2 Compatibility). APK `cz.vlacky.hra.benchmark` sha256 `8D7D6CCF565134E65D08FF5575F001B3B4C12AFDF762C569690923723D21DD36`, větev `exp/cha3-a7`, měřicí commit `3db2ac3`. Stejné APK pro C i D: C = `-ReferencePeople` (všem lidem se kreslí look 0), D = katalog 18 vzhledů. Světy `regular` a `stress`, pořadí C, D, D, C; Vánoce jen `stress` C, D. Baterie 100 → 96 %, teplota 22,0 → 28,5 °C (na začátku a na konci session). Každý pohled 18 s skutečného provozu (Vánoce 12 s); P95 je z celých snímků.

**Metoda a ověření.** `tools/experiment-3d-android.ps1 -Fixture … -Profile gameplay -PeopleOnly -KeepInstalled -Device R9TR30LB53J -Apk …`; nový `-PeopleOnly` omezí sadu na mapu, blízký nadhled, kabinu, řidiče a nový dav z výšky očí (parking, depo a mlhu vynechá). Pohled z očí je případ `crowd`: kamera má výšku 0,5 jednotky (dítě) a `landscape_lift` 0,05 místo 0,85, dívá se podél nástupiště, ne přes koleje. Dav tvoří 12 postav na nástupišti a 2 cestující na loďce, v C i D stejné. `BENCH_3D_PEOPLE` vypisuje unikátní kreslené looky: C má ve všech případech jediný look 0, D regular 13 (dav 15), D stress 17 (dav 17), Vánoce D 17. Počty osob: regular 28 (18 ve vozidlech, 10 na zemi), dav 42 (2 na loďce); stress 72 (62 ve vozidlech), dav 86; Vánoce 77. V D stress chybí look 5, proto 17 z 18. Vozidla jsou rozjetá a ujetá vzdálenost se ověřuje (auta ≈ 9,2 tis., vlaky ≈ 1,59 tis. jednotek za 18 s; jinak běh skončí chybou). Paměť: PSS z `dumpsys meminfo` (kB / 1024), video z `RENDER_VIDEO_MEM_USED`; `OS.get_static_memory_usage()` vrací 0, statická paměť tedy není dostupná. Data: [character-art-iii-a7-2026-12-08.json](benchmarks/character-art-iii-a7-2026-12-08.json).

**P95, průměr, draw calls a PSS** (průměr dvou běhů; P95 je průměr dvou P95, plné hodnoty a maxima jsou v JSONu; tučně = nad limitem 40 ms):

| Svět | Pohled | P95 C | P95 D | Δ P95 | Ø C | Ø D | Draw C | Draw D | PSS C | PSS D |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| regular | mapa | 22,8 | 23,5 | +0,7 | 18,3 | 18,4 | 496 | 497 | 310 | 316 |
| regular | blízký nadhled | 36,3 | 36,9 | +0,6 | 28,8 | 28,3 | 260 | 260 | 359 | 364 |
| regular | kabina | 31,5 | 32,4 | +0,9 | 25,2 | 25,3 | 199 | 199 | 366 | 372 |
| regular | řidič | 27,1 | 28,2 | +1,1 | 22,3 | 22,4 | 192 | 191 | 367 | 373 |
| regular | dav z očí | 31,5 | **47,3** | **+15,9** | 21,8 | 23,0 | 183 | 183 | 370 | 378 |
| stress | mapa | 34,9 | 38,1 | +3,2 | 28,0 | 28,5 | 524 | 523 | 318 | 322 |
| stress | blízký nadhled | **46,7** | **55,4** | +8,8 | 36,6 | 38,4 | 303 | 303 | 365 | 368 |
| stress | kabina | **49,7** | **57,4** | +7,7 | 37,6 | 39,3 | 237 | 236 | 373 | 376 |
| stress | řidič | **49,3** | **57,9** | +8,6 | 37,8 | 40,2 | 242 | 240 | 373 | 376 |
| stress | dav z očí | **54,6** | **73,0** | **+18,4** | 39,2 | 43,4 | 201 | 201 | 375 | 379 |

Video paměť: 114–116 MB (mapa), 126–137 MB (3D pohledy); rozdíl C/D ≤ 3,4 MB. Grafická složka PSS je u davu ≈ 100 MiB (EGL + GL mtrack). Běžný provoz se do limitu vejde jen v regular kromě davu v D; stress je nad limitem už v C (kromě mapy) a D ho zhoršuje o 3–18 ms. Nejhorší snímky: regular near C 72,6 ms, stress kabina C 88,3 ms, stress dav D 96,9 ms. V regular davu jsou draw calls i průměr téměř shodné (183 vs 183, 21,8 vs 23,0 ms), ale D má těžký konec (P95 47,3 ms); příčina není izolovaná, kandidátem je stavba a výměna variant look × barva × LOD (105 vs 15) při pohybu vozidel.

**Vánoce (stress, 12 případů).** Přehled po prostředích, průměr tří pohledů:

| Prostředí | P95 C | P95 D | Ø C | Ø D | Draw C | Draw D | PSS C | PSS D |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| zima, den | 86,7 | 87,7 | 62,0 | 63,4 | 279 | 279 | 366 | 375 |
| zima, večer | 87,4 | 87,8 | 62,4 | 64,9 | 295 | 297 | 377 | 387 |
| Vánoce, den | 89,0 | 90,3 | 65,4 | 66,1 | 340 | 342 | 385 | 402 |
| Vánoce, večer | 92,0 | 92,9 | 66,9 | 68,3 | 374 | 375 | 393 | 409 |

Vánoční scéna je náročná sama o sobě (i C 85–93 ms P95, tedy 2× nad limitem); rozmanité vzhledy přidají 0,4–1,3 ms P95 a 9–17 MB PSS. Nejhorší snímek 118,0 ms (D, vánoční večer, řidič).

**První příprava 3D a studená cache postav.** Benchmark staví svět synchronně, proto je nejdelší snímek celý build (2,0–2,8 s); hra sama přípravu skládá po dávkách, takže to není snímek běžného hraní. Postavám patří rozdíl spawnu C→D a `shape_ms` / `variant_ms`:

| Případ | Spawn C / D | Build C / D | Nejdelší snímek C / D | Tvary C / D | Varianty C / D | Stavba tvarů C / D | Varianty ms C / D |
|---|---:|---:|---:|---:|---:|---:|---:|
| regular mapa | 2,24 / 2,55 s | 1,69 / 2,01 s | 2,02 / 2,34 s | 3 / 39 | 15 / 72 | 24 / 313 ms | 11 / 52 ms |
| regular dav | 2,23 / 2,57 s | 1,73 / 2,07 s | 2,04 / 2,37 s | 3 / 45 | 15 / 105 | 23 / 363 ms | 11 / 90 ms |
| stress mapa | 2,50 / 2,97 s | 1,83 / 2,31 s | 2,22 / 2,69 s | 3 / 51 | 15 / 144 | 23 / 405 ms | 10 / 104 ms |
| stress dav | 2,49 / 2,97 s | 1,87 / 2,35 s | 2,24 / 2,72 s | 3 / 51 | 15 / 162 | 23 / 407 ms | 11 / 126 ms |
| Vánoce, den, přehled | 2,55 / 3,04 s | 1,76 / 2,36 s | 2,28 / 2,78 s | 6 / 102 | 30 / 300 | 50 / 874 ms | 25 / 262 ms |

První snímek s davem (během zahřívání) je v D delší: 1,79 → 2,00 s (regular) a 1,98 → 2,21 s (stress). Dav se přidává po spawnu a před zahříváním, takže jde o jeho první vykreslení včetně variant. Vánoce staví v D všech 102 tvarů (18 looků × 3 LOD × 2 stavy čepice) a 874 ms jen za tvary; C 50 ms.

**Odchylky a meze.** Drift mezi prvním a posledním během stejné varianty je ≤ 1,9 ms P95; teplota stoupla z 22,0 na 28,5 °C. Parking, depo a mlha se neměřily (bez lidí, `-PeopleOnly`), takže tabulka není 1:1 s dřívějším `gameplay` během z 2026-12-07, kde regular vycházel obdobně (mapa 22,2; near 34,6; kabina 31,3; řidič 27,0). Vánoce jsou jen na `stress`, na `regular` neověřené. Moto G73 zůstává otevřený.

**Diagnóza chvostu na PC (2026-12-08, `stress`, C vs D, `-PeopleOnly`).** Měření běželo na RTX 4060 Laptop, Compatibility/OpenGL, stejná davová scéna; C = `-ReferencePeople`, D = katalog. Cílem bylo oddělit CPU a GPU a ověřit, zda D neperiodicky něco nestaví.

| Pohled | Ø frame C/D | P95 C/D | GPU Ø C/D | GPU P95 C/D | `view.payloads` C/D | `model_lod.update` C/D | Unik. meshe C/D | Vertex data C/D |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| near | 10,56 / 10,67 ms | 11,86 / 12,24 ms | 1,76 / 1,62 ms | 2,04 / 1,96 ms | 1,15 / 1,16 ms | 0,015 / 0,015 ms | 5 / 48 | 222 / 247 kB |
| crowd | 11,23 / 12,62 ms | 11,52 / 13,54 ms | 1,72 / 1,85 ms | 1,95 / 2,22 ms | 1,28 / 1,31 ms | 0,015 / 0,016 ms | 10 / 62 | 1 011 / 1 030 kB |

- **CPU se neliší:** `_sync_payloads` (`view.payloads`) i `model_lod.update` jsou C/D prakticky shodné; `shapes_built` a `variants_built` během ustáleného intervalu jsou **0/0** v C i D. Periodická stavba variant tedy chvost nevysvětluje; stavba proběhne jen při spawnu (C 3 tvary/15 variant, D 51/144–162, `shape_ms` 6 vs 105 ms, `variant_ms` 2 vs 21 ms) a v měřeném okně už ne.
- **GPU na PC není úzké hrdlo:** viewport GPU čas je 1,6–1,9 ms a C/D se neliší. Draw calls i primitiva jsou shodné (crowd 422/422, 429 068/427 980).
- **Co se v D mění:** počet **unikátních meshů/vertex bufferů** roste 5→48 (near) a 10→62 (crowd), ale celkový objem vertex dat je téměř stejný (+1,9–11,5 %). Formát je **0x80000100F**, nekomprimovaný. *Oprava (Performance Recovery):* údaj 44 B/vrchol byl odhad z příznaků formátu; skutečné buffery z `RenderingServer.mesh_get_surface` mají 24 B/vrchol (pozice 12 + oktaedrická normála 4 + tangenta 4 ve vertex bufferu, barva RGBA8 4 v attribute bufferu) a 16bit indexy. Tangentu engine doplní i bez textur; je to 17 % vertex dat, ne 36 %.
- **Komprese atributů:** `Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES` se na PC chová podle očekávání (formát 0x82000100F), ale mění normály až o 0,0507, pozice o 1,04e-5 a barvy přesně. Golden look 0 i test shody variant proto padají; P95 se na PC nezvýšilo ani nesnížilo (D near 12,24→12,57 ms, crowd 13,54→13,03 ms, šum). Komprese se **nezapnila** – nebyl prokázaný přínos a rozbila by bitovou shodu look 0.
- **Závěr (překonaný, viz Performance Recovery):** hypotéza GPU/ovladače se nepotvrdila; na Moto G73 je příčinou CPU hlavního vlákna, totiž 2D kresba vzhledů postaviček během 3D zobrazení, kterou PC sonda nezachytila, protože neměřila `cargo._draw`. Původní text: potvrzená je pouze změna počtu vertex bufferů, ne jejich objemu; CPU ani stavba variant v ustáleném běhu se neliší. Nejpravděpodobnější příčina A7 chvostu je GPU/ovladač (Adreno 610, tile-based, více přepnutí bufferů a čtení tangent), ale PC ji nedokáže reprodukovat. Malá bezpečná oprava bez nového shaderu není: nejbližší kandidát je odstranění nepoužité tangenty (podle opraveného formátu 24→20 B/vrchol, −17 %; viz varianta F níže), což vyžaduje zásah do tvorby meshe nebo engine cesty, a komprese mění normály. Doporučení: zopakovat C/D na A7 na finální revizi a případně samostatně experimentovat s kompresí/odstraněním tangent, ne ji zapínat naslepo.

## Performance Recovery (2026-12-08)

Větev `exp/cha3-perf` (z `experiment/character-art-iii` `1322a92`). Cíl: najít, proč má D (18 vzhledů) na Galaxy Tab A7 horší P95 než C, a připravit měřitelné varianty. Příčina je na Moto G73 nalezená (2D kresba postaviček během 3D, viz Rozlišovací testy) a opravy O1 a O2 jsou implementované a na Moto G73 ověřené (viz Opravy O1 a O2); Galaxy Tab A7 byla později také změřena, finální výsledky jsou v [Závěrečném ověření](#závěrečné-ověření-2026-12-08). Hypotézy v tabulce níže jsou stav před měřením na G73.

### Skutečný formát bufferů

Změřeno přes `RenderingServer.mesh_get_surface` (Godot 4.7.2, Compatibility), ne z příznaků formátu:

| Část | Velikost | Poznámka |
|---|---|---|
| `vertex_data` | 20 B/vrchol | pozice 3× float (12 B) a za nimi samostatný proud oktaedrické normály + tangenty (4 + 4 B) |
| `attribute_data` | 4 B/vrchol | barva RGBA8 |
| `index_data` | 2 B/index | 16bit indexy (méně než 65 536 vrcholů) |
| tangenta | 4 B/vrchol (17 %) | engine ji doplní ke každé síti s normálami, i když ji materiál nepoužívá |

Look 0 LOD 0 má 1 374 vrcholů a 6 672 indexů = 27,5 kB vertex + 5,5 kB barvy + 13,3 kB indexů. LOD 2 má 70 vrcholů (≈ 2,1 kB celkem). Každá barevná varianta je samostatný `ArrayMesh`, tedy vlastní vertex, attribute i index buffer, i když pozice, normály a indexy jsou stejné jako u ostatních barev téhož tvaru. Census v `comparison.gd` (`_person_mesh_stats`, `surface_buffers`) teď čte skutečné délky a dřívější odhad 44 B/vrchol a 4 B/index nahrazuje.

Stress, dav z očí, D na PC: 86 lidí, 13 v LOD 0 a 73 v LOD 2; **62 unikátních meshů (186 bufferů), z toho 49 jsou malé LOD 2 meshe**; unikátní data 713 kB proti 242 kB v C (10 meshů). V D je skoro každá kreslená instance unikátní (instance 769 kB vs unikátní 713 kB).

### Hypotézy

| # | Hypotéza | Pro | Proti | Ověření |
|---|---|---|---|---|
| 1 | Kvantizace vsync zesiluje malý rozdíl | A7 okna 5 s: pomalé snímky D ~47–53 ms (3 intervaly) proti C ~31–33 ms (2 intervaly); průměr regular dav jen +1,1 ms | — | Vysvětluje velikost skoku P95, ne jeho příčinu |
| 2 | Extra práce GPU/ovladače při mnoha unikátních bufferech | Rozdíl D−C je na A7 celý v `main_update` (regular dav +1,0 ms, stress dav +4,1 ms), který na Androidu obsahuje `eglSwapBuffers` a čekání na GPU; `render_phase` (odeslání GL příkazů na CPU) je shodná (4,44/4,48 ms) | Na PC se neprojeví | **E** (stejná data jako C, jen víc bufferů) |
| 3 | Šířka pásma a lokalita vertex dat (tile-based Adreno čte vrcholy pro binning i pro každý tile) | Unikátní data v davu 242 → 713 kB | Celkový objem kreslených vrcholů je stejný | **E**, **F** (−17 % vertex dat), **G** |
| 4 | Obsah geometrie D (překryvy vlasů, sukní, bez cullingu) | Draw calls a primitiva shodné | Overdraw se na PC neprojevil (GPU C/D v šumu) | Pokud je E rychlé jako C a G/F nepomohou (viz níže: objem geometrie vyloučen) |
| 5 | CPU: přepnutí LOD, alokace, řazení render listu | — | Hystereze a frekvence `_head` nezávisí na looku (počet přepnutí C = D); v ustáleném běhu 0 staveb tvarů i variant; PC `_sync_payloads` a `model_lod.update` C = D; A7 `render_phase` shodná | Vyvráceno pro ustálený běh; alokace dvou řetězců na `mesh()` odstraněna |
| 6 | Přepínání VAO při řazení (víc unikátních meshů = víc `glBindVertexArray`) | Compatibility řadí podle shaderu, materiálu a geometrie, takže D přepíná ~62× místo ~10× na průchod | Cena by byla na CPU v `render_phase`, ta je na A7 shodná | Součást E |
| 7 | Upload a stall při výměně meshe | — | Všechny tři LOD se staví při vzniku postavy, v měřeném okně se nic nenahrává | Vyvráceno |

**Stav po měření na Moto G73:** hypotézy 2, 3, 4 a 6 jsou na G73 vyvrácené (E, F, L<k>, `render_scale`) a hypotéza 5 platí v jiné podobě, než se testovala: příčinou je CPU, konkrétně 2D kresba postaviček během 3D zobrazení (viz Rozlišovací testy). Na A7 zatím nic z toho ověřené není.

### Varianty (historický záznam, odstraněno)

Původní diagnostické varianty E<n>, EP, F, G, GA, L<k> a D0 byly negativní nebo jednorázové experimenty. V revizi `9204c1b` byly odstraněny z produkční cesty (`scripts/`, testů i nástrojů); v kódu zůstává jen **C** (reference, všem look 0, alias `reference` / `-ReferencePeople` / `--character-reference`) a produkční **D** (18 vzhledů), plus přepínače oprav O1/O2. Produkční kód už neobsahuje jejich větve (bucket klíče, `without_tangent`, sdílení LOD 1/2). Odstraněné varianty lze reprodukovat z revize `f460d25` a z diagnostického APK `%TEMP%\vlacky-cha3-perf\cha3-perf-2fe5fde-benchmark.apk` (sha256 `F8F341FA…CFB3E8E`, APK se nemazalo).

Tabulka níže je původní popis z doby experimentů; C a D platí dál, ostatní řádky jsou jen historie.

| Varianta | Co dělá | Unikátní meshe (stress dav, PC) |
|---|---|---|
| **C** | všichni look 0 | 10 |
| **D** | 18 vzhledů (produkce) | 62 |
| **E<n>** / **EP** | C, ale každá šablona barva × LOD rozdělená do n samostatných `ArrayMesh` se stejnými daty (round-robin po postavách); EP = vlastní sada pro každou postavu | podle n |
| **F** | D bez tangenty: surface se přestaví bez bitu `ARRAY_FORMAT_TANGENT`, vertex buffer 20 → 16 B/vrchol | jako D |
| **G** | D, LOD 1/2 sdílené v šesti skupinách siluet (obyčejné {0,3,5,9,13}, čepice {1,7,8,11,15}, culíky {2,10}, delší vlasy {4,16}, drdol {6,14}, klobouk {12,17}); LOD 0 beze změny | ≤ 6 × barvy v LOD 2 |
| **GA** | D, LOD 1/2 všech looků = look 0 (horní mez sdílení) | jako C v LOD 2 |
| **L<k>** | D, ale všichni v LOD 0 jako look k (0–17), LOD 1/2 vlastní | jako D |
| **D0** | D ve 3D, 2D portrét postavičky jako look 0 | jako D |

**F – bezpečnost (historické).** Pozice, normály, barvy a indexy jsou po dekódování bitově shodné (test), materiál tangentu nepoužívá (bez normal mapy). Render koule bez překryvů je bitově shodný; u postavy se liší 4–9 pixelů z ~10 000 na hranách koplanárních překryvů (oči, linie vlasů), při unshaded materiálu 0. Jde o jiné řešení z-fightingu, ne o změnu osvětlení. F je tedy **vizuálně shodné, ne bitově**; do produkce se nedostalo.

**G – vzhled (historické).** V LOD 1/2 přebírá look barvu vlasů a pleti zástupce skupiny, takže při přechodu LOD 0 → 1 se barva vlasů nebo pleti může viditelně „přepnout“. Šlo o změnu vzhledu, kterou uživatel neschválil; varianta se odstranila.

**H (barva mimo vertex data) – neimplementováno, zdůvodnění.** Instance uniformy v Compatibility fungují (ověřeno renderem), takže H je proveditelné: jedna síť na tvar (look × LOD × čepice) a hlavní barva jako `instance uniform`. Ale (1) H vyžaduje vlastní shader místo sdíleného `StandardMaterial3D` (riziko odlišného osvětlení) a recept `mul/add` ve vertex datech (+8–12 B/vrchol, tedy víc dat, opak F); (2) 79 % unikátních meshů v D jsou LOD 2, které levněji pokrývají G/GA; (3) má smysl jen tehdy, když E na mobilu prokáže, že stojí počet bufferů, a G bude vizuálně odmítnuto. Pak je H další krok. Měření na G73 ukázala, že 3D geometrie není příčinou regrese, takže H zůstává mimo rozsah.

Snímky variant (LOD 0/1/2 a dav, C, D, F, G, GA): [perf/variants-lod.jpg](character-art-iii/perf/variants-lod.jpg), [perf/variants-crowd.jpg](character-art-iii/perf/variants-crowd.jpg).

### Výsledky PC

RTX 4060 Laptop, Compatibility/OpenGL, `tools/character-variants-pc.ps1 -Uncapped` (vsync vypnutý, displej má 120 Hz), `gameplay -PeopleOnly`, 8 s na pohled, `model_lod_enabled = true`, střídané pořadí, 3 opakování na svět. Medián přes opakování. Data: [character-art-iii-perf-pc-2026-12-08.json](benchmarks/character-art-iii-perf-pc-2026-12-08.json).

| Stress | Ø C / D | P95 C / D | P99 C / D | GPU Ø C / D | Draw C / D | Unik. meshe C / D | Unik. data C / D |
|---|---:|---:|---:|---:|---:|---:|---:|
| mapa | 9,6 / 9,6 | 12,1 / 12,0 | 14,1 / 14,8 | — | 600 / 600 | 5 / 48 | 10 / 112 kB |
| blízký nadhled | 13,2 / 13,2 | 16,2 / 15,1 | 20,1 / 19,6 | 1,7 / 1,2 | 682 / 682 | 5 / 48 | 10 / 112 kB |
| kabina | 13,7 / 12,8 | 18,8 / 14,2 | 22,6 / 16,9 | 1,3 / 1,3 | 239 / 238 | 5 / 48 | 10 / 112 kB |
| řidič | 13,8 / 16,7 | 18,2 / 20,6 | 22,1 / 24,1 | 1,6 / 1,3 | 412 / 417 | 10 / 54 | 129 / 271 kB |
| dav z očí | 16,6 / 16,2 | 20,3 / 22,4 | 25,8 / 29,3 | 1,7 / 1,9 | 423 / 423 | 10 / 62 | 236 / 696 kB |

- **Šum PC je větší než rozdíl variant.** Rozsah P95 jedné varianty přes tři opakování je 3–12 ms (teplotní drift notebooku, občasné snímky kolem 500 ms v render fázi u všech variant). V P95 ani průměru se varianty na PC neliší. Nejlepší a nejhorší varianta se mezi pohledy mění náhodně.
- **Signál v P99 (regular, dav):** C 12,3, E6/E16/EP 12,8–13,0, ale D 17,6, F 18,2, G 18,1 a GA 17,9 ms (3 běhy, medián). P95 je přitom shodné (8,6–9,2 ms). Skupiny odpovídají telefonu (viz níže).
- **Cache a příprava:** cache postav C 0,61 MB, D 6,8–7,4 MB, E16 6,4–7,0 MB, EP 7,5–9,6 MB, G 6,0–6,5 MB, GA 5,5–6,0 MB. Stavba tvarů při spawnu C 6–7 ms, D 106–132 ms (F, G a GA podobně, sdílení LOD 1/2 šetří jen ≈ 15 %), barevné varianty C 2 ms, D 19–27 ms. Přepínání LOD (`lod_changes`) je u všech variant stejné (kabina 184–185, dav 15), v ustáleném běhu se nestaví nic.
- **Video paměť** 116–127 MB, rozdíl variant ≤ 7 MB (v šumu).

### Moto G73

Datum 2026-12-08, `moto g73 5G`, **PowerVR B-Series BXM-8-256**, OpenGL ES 3.2, Compatibility, viewport 1600×720, vsync zapnutý. Jedno APK `cz.vlacky.hra.benchmark` z commitu `da0a86a` (sha256 `90A92E9F…6FFEA4`), varianta volená parametrem požadavku, nainstalované jednou a ponechané. Skutečný provoz, 18 s na pohled, vozidla rozjetá a ujetá vzdálenost ověřená. Limit **P95 ≤ 33,3 ms**. Bezdrátové spojení přes Tailscale padalo, běhy proto proběhly na třech portech (44139, 38223, 42591) a ve více dávkách. Data: [character-art-iii-perf-moto-g73-2026-12-08.json](benchmarks/character-art-iii-perf-moto-g73-2026-12-08.json).

**Rychlá sada: dav z očí, dva průchody (dopředu a pozpátku)** (P95 jednotlivých běhů, ms; tučně nad limitem):

| Varianta | regular P95 | regular P99 | stress P95 | stress Ø | stress P99 |
|---|---:|---:|---:|---:|---:|
| C | 24,6 / 24,1 | 36,2 | **32,8** / **35,3** | 25,7 | 41,7 |
| E6 | 23,7 / 23,7 | 36,5 | 33,0 / **36,8** | 25,6 | 42,2 |
| EP | 23,8 / 23,9 | 35,5 | **34,4** / 33,3 | 25,4 | 42,4 |
| D | 25,7 / 24,8 | 44,7 | **39,6** / **45,6** | 26,8 | 49,6 |
| F | 23,5 / 25,6 | 44,6 | **39,5** / **39,7** | 25,6 | 46,9 |
| G | 14,6* / 25,8 / 24,8 | 45,0 | **40,5** / **39,8** | 25,8 | 47,3 |
| GA | 26,3 / 25,3 | 45,8 | **40,3** / **40,0** | 25,8 | 47,3 |

\* První běh G regular (14,6 ms) je odchylka: postavičky se kreslily (42 osob, 15 vzhledů, LOD 13/0/29 jako v ostatních bězích), dvě opakování dala 25,8 a 24,8 ms.

**Kompletní sada: stress, všechny pohledy s lidmi, C, D, D, C** (průměr dvou běhů; P95 jednotlivých běhů v JSONu):

| Pohled | P95 C | P95 D | Δ P95 | Ø C / D | P99 C / D | Draw C / D | Unik. meshe C / D |
|---|---:|---:|---:|---:|---:|---:|---:|
| mapa | 30,9 | 31,6 | +0,7 | 23,7 / 23,5 | 38,8 / 38,1 | 524 / 524 | 5 / 48 |
| blízký nadhled | **37,1** | **40,1** | +3,0 | 27,4 / 28,2 | 43,9 / 46,8 | 306 / 306 | 5 / 48 |
| kabina | **47,3** | **53,6** | +6,3 | 29,9 / 33,0 | 60,8 / 70,4 | 260 / 259 | 5 / 48 |
| řidič | **39,2** | **46,2** | +7,0 | 29,0 / 31,4 | 50,9 / 57,5 | 260 / 258 | 11 / 54 |
| dav z očí | **41,1** | **51,8** | **+10,7** | 28,0 / 30,7 | 47,1 / 60,0 | 220 / 221 | 10 / 62 |

Nejhorší snímek: kabina D 132,3 ms (C 92,2 ms). Ujetá vzdálenost je v C i D shodná (auta ≈ 31,9 tis., vlaky ≈ 2,8 tis. jednotek za 18 s).

**Regular, C, D, D, C** (doplněk, průměr dvou běhů):

| Pohled | P95 C | P95 D | Δ P95 | P99 C / D |
|---|---:|---:|---:|---:|
| mapa | 22,2 | 22,2 | 0,0 | 27,4 / 29,0 |
| blízký nadhled | 24,7 | 24,2 | −0,5 | 31,7 / 30,7 |
| kabina | **47,5** | **47,2** | −0,3 | 58,5 / 55,9 |
| řidič | **37,6** | **36,6** | −1,0 | 45,3 / 43,5 |
| dav z očí | 25,9 | 29,5 | +3,6 | 35,8 / 45,1 |

V regular se D projeví jen v davu (P95 +3,6 ms, P99 +9,3 ms) a zůstává pod limitem. Kabina a řidič jsou nad limitem už v C a mezi C a D se neliší. Celkem 29 běhů rychlé sady a 8 běhů kompletní sady, žádný běh se nezahodil (výpadky spojení zachytilo opakování nebo nové spuštění dávky).

### Rozlišovací testy na G73 (stress, dav z očí)

Tři série, každá se střídaným pořadím a vlastními kontrolami C a D. Varianty: **L<k>** (všichni v LOD 0 jako look k, LOD 1/2 vlastní), **D0** (3D jako D, jen 2D portrét postavičky jako look 0), `render_scale` 0,5 (3D SubViewport v polovičním rozlišení, tedy čtvrtina pixelů). P95 v ms (jednotlivé běhy):

| Série (APK) | C | D | Test |
|---|---|---|---|
| Rozlišení (`c92677c`) | 40,8 / 43,1 | 49,5 / 51,1 | C@0,5: 43,0 / 42,9; D@0,5: 50,8 / 51,4; L0: 52,0 / 49,1 |
| Vzhledy v LOD 0 (`6725e47`) | 38,1 / 40,9 | 45,5 / 49,6 | L0 48,0/51,4; L12 49,8/50,1; L4 49,6/50,1; L16 50,6/49,1; L2 49,4/50,0; L10 49,5/49,5; L6 49,0/50,5; L17 49,9/49,0; L8 50,0/49,1 |
| 2D portrét (`24c3afd`) | 37,9 / 41,3 / 41,1 | 48,5 / 49,8 / 49,5 | **D0: 40,6 / 40,3 / 41,1** |

- **Plnění to není.** Polovina rozlišení nezmění ani C, ani D (ověřeno na snímcích, počet ostrých hran klesne na polovinu). První pokus nastavoval měřítko na kořenové okno, a ne na 3D SubViewport, takže se neuplatnil. Ty běhy jsou neplatné a v JSONu nejsou.
- **Tvar LOD 0 to není.** L0 má LOD 0 bitově shodné s C, a přesto je pomalé jako D. Všech devět L<k> (šaty, delší vlasy, culíky, drdol, klobouček, kšiltovka, uniforma i look 0) je v rozmezí 48–51 ms, takže žádný prvek vzhledu ve 3D nestojí měřitelný čas.
- **Cache vrcholů to není** (PC, `person_vertex_cache` v JSONu). ACMR32 je u LOD 0 všech vzhledů 0,61–0,65 (look 0 má 0,625), ATVR asi 1,01 a svařit lze vždy jen 19 vrcholů. Přeuspořádání indexů nebo svaření vrcholů (H) nemá z čeho ubrat, a proto se neimplementovalo. Plocha povrchu se liší (look 0 0,63 m², look 12 1,00 m²), ale při polovičním rozlišení na tom nezáleží.
- **Příčinou je 2D kresba postaviček během 3D zobrazení.** D0 se od D liší jen 2D portrétem a je rychlé jako C. `cargo._draw` (před opravou O1) kreslí přes `CharacterArt.draw_character` i ve 3D režimu, kde 2D svět není vidět: postavička se překreslí při každém kroku chůze (`BOB_REDRAW_STEP`), mávnutí nebo reakci. Sonda CPU `cargo.draw_character` na PC (stress dav, 8 s, `portrait_2d_probe` v JSONu) ukazuje cenu jednoho volání: look 0 (C, E6, D0) 0,22–0,26 ms, vzhled z katalogu (D, L0) 0,55–0,57 ms, při zhruba 75 překresleních za sekundu. Na telefonu je to práce hlavního vlákna, která se promítne do `main_update` (A7 dřív: rozdíl celý v `main_update`, `render_phase` shodná).

### Závěry Performance Recovery

1. **Regresi D na Moto G73 způsobuje 2D kresba vzhledů z katalogu (`CharacterArt._person_look`), která běží i během 3D zobrazení.** S 2D portrétem look 0 (D0) je D stejně rychlé jako C (P95 40,6 proti 41,1 ms, D 49,5 ms). Žádný z variant 3D geometrie se to netýká.
2. **3D strana je v pořádku:** počet bufferů (E), tangenta (F), sdílení LOD 1/2 (G, GA), tvar LOD 0 (L<k>), plnění (`render_scale`) ani cache vrcholů na G73 rozdíl nevysvětlují. Předchozí závěr „obsah LOD 0“ byl chybný: GA i L0 byly pomalé, protože kreslily vlastní vzhled ve 2D.
3. **Velikost skoku zesiluje vsync.** Průměr se v D zvětší jen o 1–3 ms, ale P95 o 3–11 ms: pomalé snímky přeskočí do dalšího intervalu.
4. **C ve stress sama limit G73 nesplňuje** (dav 41,1 ms, kabina 47,3 ms), stress je tedy nad limitem i bez rozmanitých vzhledů.
5. **PC regresi v P95 nereprodukuje.** Sonda `cargo.draw_character` ale ukazuje stejnou příčinu a je to rychlá kontrola pro opravu.
6. **Hypotéza GPU/ovladače se nepotvrdila, příčinou je CPU hlavního vlákna.** Galaxy Tab A7 (Adreno 610) byla později změřena na finální revizi: O1/O2 regresi D odstraňují, ale `stress` zůstává nad limitem i v C; výsledky jsou v [Závěrečném ověření](#závěrečné-ověření-2026-12-08). Dřívější A7 rozdíl D−C byl také celý v `main_update` (`render_phase` shodná), což s příčinou na G73 souhlasí.

### Opravy O1 a O2

Obě opravy jsou ve větvi `exp/cha3-perf` jako samostatné commity a dají se v benchmarku vypnout každá zvlášť (`--perf-fixes=0|O1|O2|O1+O2`, `tools/experiment-3d.ps1 -PerfFixes`, Android `perf_fixes` v request JSON, ve wrapperu přípona varianty `D+O1`). Výchozí hodnota je produkce, tedy obě zapnuté. Řádek `BENCH_3D_MESH` vypisuje skutečně použitou kombinaci a Android skript ji kontroluje.

- **Proč se `cargo._draw` volá ve 3D:** 3D zobrazení 2D svět neskrývá, jen nastaví oknu `canvas_cull_mask` (`scripts/view3d/view_mode.gd:334`), takže 2D svět dál simuluje a `queue_redraw` při kroku chůze (`BOB_REDRAW_STEP`), mávnutí, reakci a změně vzhledu nebo barvy dál spouští `_draw`. Výsledek se ale nevykreslí. Skrytí 2D světa by změnilo `is_visible_in_tree()` (např. `wave()`), a proto se nepoužilo.
- **O1** (`c64cbe1`): `cargo._draw` (`scripts/cargo.gd:458`) postavičku nekreslí, když okno její vrstvu ořezává, a zařadí ji do skupiny `cargo_culled_figures`. Při návratu do 2D zavolá `view_mode.set_mode` (`scripts/view3d/view_mode.gd:336`) jedno `redraw_after_cull` a postavička se vykreslí v aktuálním stavu. Výběr, zásah dotykem, logika nákladu, náhled umístění ani výběr postavy v kabině se nemění: náhled a kabina kreslí na vlastní `Control`, ne přes `Cargo`. Test `tests/view_test.gd:374` (`_culled_figure_checks`) ověří, že ve 3D proběhne 0 volání `cargo.draw_character` a zůstane starý vzhled, a že po návratu do mapy se look i barva změněné během 3D vykreslí.
- **O2** (`2fe5fde`): vzhled z katalogu se ve světě (`BatchCanvas`) rozloží na trojúhelníky jednou pro každou trojici [look, Vánoce, barva], včetně stínu, bez transformace. Další kresby jen připojí uložené pole pod transformací postavičky (`BatchCanvas.append_recorded`, `scripts/batch_canvas.gd:51`; `scripts/character_art.gd:20`). Vrcholy jsou bitově stejné jako při přímé kresbě, protože `_add` počítá `_xf * bod` stejně. Look 0, zvířata, náhled umístění, kabina a nástrojová lišta jdou původní cestou. Cache má limit 128 položek (`LOOK_CACHE_LIMIT`), po jeho dosažení se vyprázdní, podobně jako `BOX_STYLE_LIMIT`. Položka zabírá 14–52 kB (průměr 34 kB), plná cache tedy asi 4,3 MB. Běžný svět s 5 barvami oblečení a 17 vzhledy potřebuje 85 položek.
- **Pixelová shoda O2:** 2D render všech 18 vzhledů × 3 barvy × s vánoční čepicí i bez ní, s natočenými postavičkami, na vlastním i sdíleném `BatchCanvas`, v měřítku 1 a 2. Bez cache proti přehrání z cache: **0 rozdílných pixelů, největší rozdíl kanálu 0/255**. Test `tests/character_lod_checks.gd:789` (`_2d_cache_checks`) navíc porovná pole vrcholů, barev a indexů bez cache a z cache pro všech 17 vzhledů, Vánoce i předchozí tvar na plátně (68/68 shodných) a ověří limit cache.

**PC, stress dav, 8 s, sonda `cargo.draw_character`** (data `perf_fixes` v [character-art-iii-perf-pc-2026-12-08.json](benchmarks/character-art-iii-perf-pc-2026-12-08.json)):

| Pohled | C (0) | D (0) | D+O1 | D+O2 | D+O1+O2 |
|---|---|---|---|---|---|
| 3D dav z očí, ms na volání | 0,22–0,27 | 0,54–0,69 | 0 volání | 0,067–0,074 | 0 volání |
| 3D dav z očí, ms na snímek | 0,20–0,29 | 0,52–0,81 | **0** | 0,065–0,078 | **0** |
| 2D mapa, stejný dav, ms na volání | 0,24 | 0,59–0,61 | — | **0,064–0,068** | 0,076–0,079 |
| 2D mapa, ms na snímek | 0,20–0,22 | 0,53–0,54 | — | **0,055–0,057** | 0,054–0,058 |

Postavičky se na mapě překreslují asi 95–108× za sekundu. O2 zlevní jedno volání z 0,59 na 0,066 ms, tedy 9× oproti D a 3,6× oproti look 0. P95 celého snímku PC nerozliší: ve 2D je 8,9–10,7 ms pro všechny varianty a ve 3D sleduje zátěž počítače. V opakované 3D sérii byla první půlka (zátěž CPU 1–6 %) 11,8–13,5 ms pro C, D, D+O1, D+O2 i D+O1+O2, druhá půlka 14,4–19,1 ms pro všechny (u tří z pěti běhů byla zátěž před startem 24–25 %). Na PC tedy rozhoduje sonda, plynulost musí ověřit telefon.

**Další 2D uzly kreslené ve 3D (zjištění, neopraveno):** census signálu `draw` (`BENCH_2D_DRAWS`, stress dav ve 3D, 8 s, všechny varianty, s O1 i bez něj) ukazuje: `rail_feature.gd` ≈ 1 300–2 200, `smoke.gd` ≈ 460–730, `Node2D` bez skriptu ≈ 400–630, `road_car.gd` ≈ 130–150, vestavěné skripty 15. Signál `draw` se u postaviček s O1 vyšle dál, ale `_draw` hned skončí. Cena ostatních uzlů se neměřila. Nejvíc jich má `rail_feature.gd`, a pokud se na telefonu ukáže `main_update` ve 3D jako problém, je kandidátem na stejnou opravu jako O1.

**Nezávislé review `d8cc018` (zapracováno po měření na G73):** připravenost tvarů se po změně diagnostické varianty (G, GA, L<k> → D) maže spolu se šablonami (test G → D na jedné instanci). Klíč 2D cache bere barvu na 8 bitů jako `ModelLOD`. Test O2 pokrývá druhou barvu téhož vzhledu i shodu po překročení limitu. Test O1 pokrývá přepnutí Vánoc, Zpět a novou postavičku během 3D. Obojí volá `queue_redraw` na `Cargo`, takže O1 změnu nepotřebovalo. Wrappery čtou cesty s mezerou, používají jen SDK adb, logy ukládají jen pod `%TEMP%\vlacky-*` a opakovaný běh po instalaci znovu neinstaluje. `--perf-fixes=` s prázdnou hodnotou znamená produkci a chybná varianta v příkazové řádce zastaví běh ještě před použitím ostatních argumentů.

#### Moto G73: ověření O1 a O2

APK `2fe5fde` (SHA-256 `F8F341FA…CFB3E8E`), stress, skutečný provoz 18 s na pohled, vozidla rozjetá a ujetá vzdálenost ověřená (auta ≈ 31,8–31,9 tis., vlaky ≈ 2,8 tis. jednotek). Jedna relace bez výpadku spojení (jen SDK adb, smyčka udržování spojení nemusela ani jednou připojovat). Limit **P95 ≤ 33,3 ms**. Uvádí se medián běhů, v hranatých závorkách jednotlivé běhy. Průměr, P99, nejhorší snímek a nejhorší 5s okno jsou zvlášť. Data: `perf_fixes` v [character-art-iii-perf-moto-g73-2026-12-08.json](benchmarks/character-art-iii-perf-moto-g73-2026-12-08.json).

**Rychlá sada: každá oprava zvlášť, potom kombinace** (střídané pořadí dopředu a pozpátku; C+0 zahrnuje 5 běhů z kroků 1–3):

| Pohled | Varianta | P95 | Průměr | P99 | Max | Nejhorší 5 s (P95) | `main_update` |
|---|---|---|---:|---:|---:|---:|---:|
| 3D dav z očí | C+0 | 34,3 [36,0 / 34,3 / 33,6 / 34,5 / 33,1] | 25,5 | 41,6 | 61,0 | 38,9 | 21,2 |
| 3D dav z očí | D+0 | 40,7 [40,0 / 41,1 / 40,7] | 26,2 | 48,4 | 61,6 | 45,7 | 21,9 |
| 3D dav z očí | **D+O1** | **29,0** [28,8 / 29,0 / 29,3] | 24,7 | 36,8 | 60,9 | 31,8 | 20,4 |
| 3D dav z očí | **D+O1+O2** | **28,9** [28,7 / 29,1] | 24,4 | 37,4 | 60,5 | 30,6 | 20,1 |
| 2D mapa, týž dav | C+0 | 28,3 [28,3 / 28,7 / 29,0 / 28,0 / 28,0] | 19,4 | 35,4 | 57,5 | 32,9 | 15,4 |
| 2D mapa, týž dav | D+0 | 33,6 [33,6 / 33,8 / 32,8] | 20,1 | 43,2 | 70,5 | 38,9 | 16,2 |
| 2D mapa, týž dav | **D+O2** | **26,0** [27,5 / 26,0 / 26,0] | 19,3 | 32,7 | 54,7 | 30,6 | 15,3 |
| 2D mapa, týž dav | **D+O1+O2** | **25,8** [25,2 / 26,3] | 18,9 | 30,6 | 52,6 | 27,9 | 14,9 |

**Kompletní sada, produkce (obě opravy zapnuté), pořadí C, D, D, C, všechny 3D pohledy s lidmi:**

| Pohled | P95 C | P95 D | Δ | Průměr C / D | P99 C / D | Max C / D |
|---|---|---|---:|---:|---:|---:|
| mapa | 28,4 [28,3 / 28,4] | 27,8 [28,4 / 27,2] | −0,6 | 20,2 / 20,5 | 32,7 / 31,6 | 51,5 / 50,6 |
| blízký nadhled | 28,8 [29,1 / 28,5] | 28,5 [28,6 / 28,4] | −0,3 | 24,4 / 24,4 | 39,0 / 34,2 | 63,3 / 58,6 |
| kabina | **36,3** [35,8 / 36,8] | **36,1** [35,5 / 36,7] | −0,2 | 25,9 / 26,1 | 50,0 / 53,1 | 82,5 / 84,0 |
| řidič | 29,9 [30,1 / 29,7] | 30,0 [30,2 / 29,8] | +0,1 | 25,3 / 25,3 | 43,4 / 42,5 | 63,9 / 71,0 |
| dav z očí | 28,9 [29,2 / 28,7] | 29,4 [29,5 / 29,2] | +0,5 | 24,6 / 24,9 | 34,9 / 36,0 | 66,5 / 67,8 |

- **O1 odstraňuje regresi ve 3D.** D v davu z očí klesne ze 40,7 na 29,0 ms (−11,7 ms) a je pod limitem. Je dokonce rychlejší než C bez oprav (34,3 ms), protože i C ve 3D zbytečně kreslilo 2D postavičky (look 0).
- **O2 odstraňuje regresi ve 2D.** Na mapě klesne D z 33,6 na 26,0 ms, tedy pod C bez oprav (28,3 ms). Bez O2 byl D na mapě těsně nad limitem.
- **Kombinace** dává 28,9 ms ve 3D a 25,8 ms ve 2D. Ve 3D O2 nic nepřidá, protože O1 postavičky ve 3D nekreslí vůbec.
- **V produkci se C a D na G73 neliší** v žádném pohledu: rozdíl P95 je −0,6 až +0,5 ms, průměr nejvýš +0,3 ms. Regrese rozmanitých vzhledů je na Moto G73 vyřešená.
- **Kabina je nad limitem v C i D** (36,1–36,3 ms, nejhorší 5 s okno 48–50 ms). Nesouvisí s postavičkami: kabina ve stress byla nad limitem už před Character Art III (35,8 ms na `7fa4150`, viz PLAN.md). Zůstává otevřená jako samostatná věc.
- Průměr se mezi D+0 a D+O1 liší jen o 1,5 ms, P95 ale o 11,7 ms: pomalé snímky přeskakovaly do dalšího intervalu vsync (hypotéza 1). Nejhorší jednotlivé snímky (50–84 ms) opravy nemění. Jsou ve všech variantách a jde o jiné špičky.
- Absolutní čísla nejsou přímo srovnatelná s dřívější kompletní sadou (APK `da0a86a`, jiná relace: dav C 41,1 / D 51,8 ms). Srovnání oprav proto platí jen uvnitř této relace.
- **Galaxy Tab A7 se v této sadě neměřila.** Na A7 se tehdy nic neprohlašovalo; později byla změřena na finální revizi, výsledky jsou v [Závěrečném ověření](#závěrečné-ověření-2026-12-08).

### Mobilní měření: postup a příkazy

Jedno APK `cz.vlacky.hra.benchmark` obsahuje všechny varianty; varianta se volí parametrem požadavku `character_variant`, takže se mezi experimenty nesestavuje ani neinstaluje. Pravidla: vždy `-KeepInstalled` a `-Device <id>`, benchmark nikdy neodinstalovávat, `cz.vlacky.hra`, `cz.vlacky.hra.shadowprobe` ani uživatelské světy se nemění. Logy do `%TEMP%\vlacky-cha3-perf\<zařízení>\`. Měří se skutečný provoz (ne pevný krok), vozidla se rozjedou a skript ověří ujetou vzdálenost. Limity P95: **Moto G73 ≤ 33,3 ms**, **Galaxy Tab A7 ≤ 40 ms**.

```powershell
# 1) APK jednou na PC (bez zařízení)
.\tools\android.ps1 -Release -View3DProbe -Output "$env:TEMP\vlacky-cha3-perf\cha3-perf-benchmark.apk"

# 2) Rychlá diagnostická sada: dav z očí, regular + stress, varianty dopředu a pozpátku.
#    První běh nainstaluje/aktualizuje APK (adb install -r, data zůstanou), další ho jen použijí.
.\tools\character-variants-android.ps1 -Device <id> -Apk "$env:TEMP\vlacky-cha3-perf\cha3-perf-benchmark.apk" `
    -KeepInstalled -Set Quick -Variants C,D,E6,EP,F,G,GA -Repeats 2 -LogRoot "$env:TEMP\vlacky-cha3-perf\<zařízení>"
#    Při pokračování po výpadku přidej -ReuseInstalled (nic se neinstaluje).

# 3) Kompletní ověřovací sada: všechny pohledy s lidmi, stress, C,X,X,C (X = nejlepší varianta)
.\tools\character-variants-android.ps1 -Device <id> -Apk "$env:TEMP\vlacky-cha3-perf\cha3-perf-benchmark.apk" `
    -KeepInstalled -ReuseInstalled -Set Full -Variants C,X,X,C -Fixtures stress -LogRoot "$env:TEMP\vlacky-cha3-perf\<zařízení>"

# Jednotlivý běh bez wrapperu
.\tools\experiment-3d-android.ps1 -Device <id> -KeepInstalled -Apk <apk> -ReuseInstalled -Fixture stress `
    -Profile gameplay -PeopleOnly -PeopleViews crowd -CharacterVariant G
```

- **Moto G73** (Tailscale): `-Device 100.80.203.28:<port>`, port ověř přes `adb devices`. Používej jen SDK adb (`%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`): na PC je i jiná verze adb v `C:\Android\platform-tools`, a když se střídají, každá ukončí server té druhé a bezdrátové spojení spadne. Spojení s G73 ale padalo zhruba jednou za minutu i při použití jen SDK adb (port zůstal platný, `adb connect` ho hned obnovil). Při měření proto vedle wrapperu běžela smyčka, která každých 15 s zkontroluje `adb devices` a případně znovu zavolá `adb connect`. Wrapper navíc běh, který kvůli výpadku nezačal, až třikrát zopakuje.
- **Galaxy Tab A7** (USB): `-Device R9TR30LB53J`; stejné příkazy, logy do `%TEMP%\vlacky-cha3-perf\a7\`.

**Ověření oprav O1 a O2** (APK `2fe5fde`, sestavené, `%TEMP%\vlacky-cha3-perf\cha3-perf-2fe5fde-benchmark.apk`). Přípona `+0`, `+O1`, `+O2` nebo `+O1+O2` za variantou volí opravy, bez přípony běží produkce (obě opravy zapnuté). Starší APK `perf_fixes` neznají a přípona u nich skončí chybou kontroly. Pohled `crowd` je dav z očí ve 3D, `crowd_2d` je tentýž dav na 2D mapě. Pořadí podle zadání: nejdřív každá oprava zvlášť, potom kombinace.

> Historické příkazy níže patří k revizi `f460d25` a APK `2fe5fde`; obsahují i odstraněné varianty (D0). Dnešní nástroje přijímají jen C/D a opravy O1/O2. Aktuální příkazy pro Galaxy Tab A7 jsou v [Závěrečném ověření](#závěrečné-ověření-2026-12-08).

```powershell
$apk = "$env:TEMP\vlacky-cha3-perf\cha3-perf-2fe5fde-benchmark.apk"
$dev = '100.80.203.28:<port>'   # Moto G73; Galaxy Tab A7: 'R9TR30LB53J'
$log = "$env:TEMP\vlacky-cha3-perf\g73-fix"   # A7: ...\a7-fix
# 1) 3D, stress dav: C, D, D+O1 (střídavě dopředu a pozpátku). První běh APK nainstaluje přes install -r.
.\tools\character-variants-android.ps1 -Device $dev -Apk $apk -KeepInstalled -Set Quick -QuickViews crowd `
    -Fixtures stress -Variants C+0,D+0,D+O1 -Repeats 3 -LogRoot $log
# 2) 2D mapa, stress dav: C, D, D+O2
.\tools\character-variants-android.ps1 -Device $dev -Apk $apk -KeepInstalled -ReuseInstalled -Set Quick -QuickViews crowd_2d `
    -Fixtures stress -Variants C+0,D+0,D+O2 -Repeats 3 -LogRoot $log
# 3) Kombinace ve 3D i 2D proti C bez oprav
.\tools\character-variants-android.ps1 -Device $dev -Apk $apk -KeepInstalled -ReuseInstalled -Set Quick -QuickViews crowd,crowd_2d `
    -Fixtures stress -Variants C+0,D+O1+O2 -Repeats 2 -LogRoot $log
# 4) Kompletní sada: všechny 3D pohledy s lidmi (mapa, blízký nadhled, kabina, řidič, dav), stress,
#    pořadí C,X,X,C; C bez oprav proti produkci. 2D mapu pokrývá krok 2 (crowd_2d není součástí Full).
.\tools\character-variants-android.ps1 -Device $dev -Apk $apk -KeepInstalled -ReuseInstalled -Set Full `
    -Fixtures stress -Variants C+0,D+O1+O2,D+O1+O2,C+0 -LogRoot $log
# A7 navíc, po krocích 1–3 s $dev = 'R9TR30LB53J' (APK už je nainstalované): D0 jako kontrola diagnózy
.\tools\character-variants-android.ps1 -Device R9TR30LB53J -Apk $apk -KeepInstalled -ReuseInstalled -Set Quick -QuickViews crowd `
    -Fixtures stress -Variants D0+0 -Repeats 2 -LogRoot "$env:TEMP\vlacky-cha3-perf\a7-fix"
```

Očekávání podle PC sondy: ve 3D D+O1 ≈ C (D0 na G73 bylo 40,6 ms proti C 41,1 a D 49,5), ve 2D D+O2 ≤ C. Úspěch se posoudí podle P95 celého snímku a `main_update`, ne podle sondy.

- Každý běh vypíše `BENCH_3D_MESH` (P50, přepnutí LOD, unikátní meshe/buffery/bajty postav, cache) a wrapper ověří, že aplikace opravdu kreslila požadovanou variantu.

## Závěrečné ověření (2026-12-08)

### Odstranění diagnostických variant

Větev `exp/cha3-final` z `experiment/character-art-iii` `f460d25`; rozhodnutí vedoucího. Varianty **E<n>, EP, F, G, GA, L<k> a D0** byly negativní nebo jednorázové experimenty, takže se z produkční cesty odstranily:

- `scripts/person_look_assign.gd`: zůstává jen `reference_only` (C) a produkční D; `character_variant`, `variant_buckets`, `variant_family`, `portrait_look` a parsování E/F/G/L/D0 zmizely. `set_variant` přijímá jen `C`, `D` a alias `reference`; `variant_serial` se zvyšuje jen při přepnutí C/D.
- `scripts/view3d/model_lod.gd`: pryč jsou větve pro F (`without_tangent`), G/GA (`SILHOUETTE_GROUP`, `_shape_look`), E (`_next_bucket`, bucket klíč) a `character_bucket`. `_sync_variant` zůstává jen kvůli zahození šablon a připravenosti při přepnutí C↔D.
- `scripts/cargo.gd` kreslí 2D portrét přes `display_look`, ne `portrait_look` (D0).
- Testy a nástroje: `tests/character_lod_checks.gd` už neobsahuje testy odstraněných variant; `tests/view_test.gd` naopak rozšiřuje O1. `tools/character-variants-*.ps1`, `tools/experiment-3d*.ps1` a benchmark/experiment přijímají jen C/D (plus O1/O2), výchozí sady jsou C a D. Produkční kód neobsahuje žádnou větev odstraněné varianty; sken v testu to hlídá.
- Reprodukce: odstraněné varianty jsou v revizi **`f460d25`** a v diagnostickém APK **`%TEMP%\vlacky-cha3-perf\cha3-perf-2fe5fde-benchmark.apk`** (sha256 `F8F341FA…CFB3E8E`). APK se nemazalo. S tehdejšími nástroji z `f460d25` jde kterákoli varianta znovu spustit; dnešní nástroje ji už odmítnou.

### Testy a render

- `tests/run.ps1 -Profile Full`: **7169 kontrol, 0 selhaných sad, 143,6 s** (3 workeři; proti dřívějším 7129 kontrolám navíc nové O1/O2 kontroly). `-Suite view`: **2020 kontrol, 0 selhání, 21,9 s**.
- Golden test look 0 v `tests/character_lod_checks.gd` (`_person_checks`) prošel beze změny čísel: look 0 je stále bitově shodný s původním C a D beze změny (odstranění větví se v produkci neprojevilo). Testy dále ověřují, že C používá stejný look 0 mesh jako D a že po C→D jedna cache připraví skutečný look 5, ne referenční tvar.
- Nové O1 kontroly v `tests/view_test.gd` (`_culled_figure_checks`): pět cyklů 2D→3D→2D se změnou vzhledu, barvy i Vánoc během 3D; Vánoce zapnuté i vypnuté během 3D a na mapě; Zpět i Znovu během 3D a po návratu do 2D; nová postavička během 3D. Po každém návratu se ověří aktuální `_drawn_look`, `_drawn_color` a `_drawn_christmas`; během 3D zůstává stará kresba a postava je ve skupině `cargo_culled_figures`.
- O2 kontroly v `tests/character_lod_checks.gd` (`_2d_cache_checks`): druhá barva téhož vzhledu má vlastní záznam, shoduje se s nekachetovanou kresbou a první barva si po ní drží svou; šum pod 8 bitů sdílí záznam; při dosažení limitu 128 se cache celá invaliduje a zůstane jen nový záznam; po vyčištění se všech 17 vzhledů × 2 barvy znovu nahraje a stále odpovídá přímé kresbě.
- Vizuální kontrola na PC: skutečný render `%TEMP%\vlacky-cha3-final\o1-2d-return.png` (1280×720, Compatibility/OpenGL, RTX 4060 Laptop). Postavička se během 3D změnila na look 9 a barvu `3f6f8a`, zapnuly se Vánoce; po návratu do 2D je na mapě modrá postavička s červenou vánoční čepicí. Render je jen v temp, v repozitáři není.

### Benchmark APK

| | |
|---|---|
| Revize | `8ba046c` (finální revize po nezávislém review; produkční kód bez změny) |
| Cesta | `%TEMP%\vlacky-cha3-final\cha3-final-8ba046c-benchmark.apk` |
| Balíček | `cz.vlacky.hra.benchmark` (aapt: `versionCode 22001`, `versionName 0.22.1`) |
| Velikost | 104 238 259 B (99,4 MiB) |
| SHA-256 | `A68825F481559009A5C38DD40169ADB94059EDC01946CF6FBAEC7F9F8B9310F4` |
| Podpis | APK Signature Scheme v2, 1 podepisující |

Starší APK `%TEMP%\vlacky-cha3-final\cha3-final-9204c1b-benchmark.apk` (sha256 `862440F03E7687C7CB62A9A7A419AF11C4C0B351BA5BEB43E02CE5A83175B5C2`) se nemazal: odpovídá měření na Moto G73. Nový APK z `8ba046c` se na G73 neinstaloval ani neměřil, protože produkční kód se nezměnil.

### Moto G73 – kontrolní ověření produkce

`moto g73 5G`, PowerVR B-Series BXM-8-256, OpenGL ES 3.2 Compatibility, viewport 1600×720, vsync zapnutý; USB sériové číslo `ZY22HCGNVX`, jen SDK adb. Skutečný provoz, 18 s na pohled, vozidla rozjetá a ujetá vzdálenost ověřená. Sada: `regular` i `stress`, pohledy `crowd` (dav z očí ve 3D) a `crowd_2d` (týž dav na 2D mapě), pořadí **C, D, D, C**, produkce s O1+O2. Limit **P95 ≤ 33,3 ms**. APK se jednou nainstaloval, další běhy ho jen použily; benchmark zůstal nainstalovaný. Teplota a baterie se tentokrát nezapisovaly. Data: [character-art-iii-final-g73-2026-12-08.json](benchmarks/character-art-iii-final-g73-2026-12-08.json).

| Svět | Pohled | Var. | P95 běhy | Ø P95 | Ø | P99 | Max | Nejhorší 5 s | `main_update` |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| stress | 3D dav z očí | C | 29,03 / 28,33 | 28,68 | 24,37 | 39,56 | 60,45 | 30,65 | 20,17 |
| stress | 3D dav z očí | D | 28,54 / 28,81 | 28,67 | 24,67 | 37,00 | 64,07 | 30,37 | 20,34 |
| stress | 2D mapa, týž dav | C | 28,88 / 28,32 | 28,60 | 19,24 | 36,62 | 54,91 | 32,58 | 15,25 |
| stress | 2D mapa, týž dav | D | 26,08 / 25,72 | 25,90 | 19,17 | 30,75 | 59,69 | 27,45 | 15,17 |
| regular | 3D dav z očí | C | 20,43 / 20,37 | 20,40 | 16,85 | 26,75 | 74,19 | 23,85 | 10,47 |
| regular | 3D dav z očí | D | 20,16 / 20,25 | 20,21 | 16,80 | 23,74 | 60,86 | 21,99 | 10,48 |
| regular | 2D mapa, týž dav | C | 25,84 / 26,53 | 26,18 | 17,61 | 44,98 | 55,90 | **36,76** | 10,91 |
| regular | 2D mapa, týž dav | D | 24,15 / 22,19 | 23,17 | 17,07 | 35,59 | 54,31 | 28,65 | 9,81 |

- **Všechna P95 jsou pod limitem 33,3 ms.** V produkci se C a D neliší: stress 3D −0,01 ms, stress 2D −2,70 ms, regular 3D −0,19 ms, regular 2D −3,01 ms (D je v 2D díky O2 rychlejší). `main_update` je shodný nebo nižší u D; draw calls jsou 219–220 (stress) a 198–208 (regular), people 86/42, unikátní looky C 1, D 17/15.
- **Výjimky zvlášť:** P99 a jednotlivé snímky nad limitem zůstávají (stress 3D C 39,6 / D 37,0 ms; stress 2D C 36,6 / D 30,8; regular 2D C 45,0 / D 35,6; regular 3D 26,8 / 23,7). Maxima jsou 48,7–74,2 ms ve všech variantách. Nejhorší 5s okno překročilo limit jen regular C na 2D mapě (36,8 ms); regular D 28,6, stress C 32,6, stress D 27,4. Jsou to krátké špičky, ne posun celé distribuce.
- **Srovnání s APK `2fe5fde`** (stejný telefon, jiná relace; hodnoty z [character-art-iii-perf-moto-g73-2026-12-08.json](benchmarks/character-art-iii-perf-moto-g73-2026-12-08.json)):

| Pohled (stress) | 2fe5fde C | nový C | 2fe5fde D | nový D |
|---|---:|---:|---:|---:|
| 3D dav z očí, P95 | 28,95 | 28,68 | 29,35 | 28,67 |
| 2D mapa, P95 | 28,3 (C+0) | 28,60 | 25,75 (D+O1+O2) | 25,90 |
| 3D dav, `main_update` | 20,29 | 20,17 | 20,46 | 20,34 |
| 2D mapa, `main_update` | 15,42 (C+0) | 15,25 | 14,86 (D+O1+O2) | 15,17 |

  U 2D mapy neměl starý JSON produkční C/D (jen C+0 a D+O1+O2); pro look 0 je ale O2 bez vlivu a O1 se na 2D mapě neuplatní, takže hodnoty jsou srovnatelné. Absolutní čísla mezi relacemi kolísají; rozhodující je, že produkce zůstala pod limitem a C ≈ D.

První pokus wrapperu `character-variants-android.ps1` selhal až po změření prvního běhu na `Move-Item` (cesta z logu obsahovala ANSI kódy). Data z něj se nepoužila; wrapper se opravil (odstranění ANSI a vytvoření cílové složky) a celá sada se změřila znovu. To je změna nástroje, ne herního kódu.

### Galaxy Tab A7 – finální ověření (2026-12-08)

Tablet `R9TR30LB53J` (Samsung SM-T500, Adreno 610, OpenGL ES 3.2 Compatibility) byl připojený večer; limit **P95 ≤ 40 ms**. Měřeno na APK `8ba046c` (sha256 `A68825F4…9310F4`), USB, jen SDK adb, skutečný provoz 18 s na pohled, vozidla rozjetá a ujetá vzdálenost ověřená. Pořadí: rychlá diagnostická sada, potom kompletní produkce C, D, D, C a doplněk 2D mapy. Baterie na konci 60 %, teplota 29,5 °C; počáteční hodnoty se tentokrát nezapisovaly. Balíčky po měření: `cz.vlacky.hra` i `cz.vlacky.hra.benchmark` zůstaly nainstalované, benchmark se aktualizoval 21:47:24 a běžná hra se neměnila. Data: [character-art-iii-final-a7-2026-12-08.json](benchmarks/character-art-iii-final-a7-2026-12-08.json).

**Rychlá diagnostická sada, 3D dav z očí** (2 běhy, P50 / P95 / Ø / P99 / max / nejhorší 5 s / `main_update`, ms):

| Svět | Var. | P50 | P95 | Ø | P99 | Max | 5 s | main |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| regular | C+0 | 20,27 | 31,58 | 21,70 | 38,31 | 67,72 | 36,69 | 15,61 |
| regular | D+0 | 20,16 | **46,60** | 22,86 | 55,24 | 68,12 | 53,17 | 16,70 |
| regular | D+O1 | 19,79 | 24,65 | 20,70 | 29,13 | 57,60 | 26,90 | 14,66 |
| regular | D+O2 | 20,31 | 25,84 | 21,34 | 32,34 | 58,85 | 31,57 | 15,23 |
| regular | **D** | 19,73 | **24,93** | 20,69 | 28,65 | 59,04 | 27,00 | 14,56 |
| stress | C+0 | 35,07 | **54,00** | 37,96 | 60,38 | 73,83 | 58,48 | 31,47 |
| stress | D+0 | 35,75 | **71,23** | 42,23 | 84,97 | 91,91 | 82,98 | 35,56 |
| stress | D+O1 | 33,46 | **44,95** | 35,76 | 53,32 | 79,66 | 54,42 | 29,25 |
| stress | D+O2 | 35,22 | **47,68** | 36,87 | 54,80 | 75,52 | 53,37 | 30,40 |
| stress | **D** | 33,47 | **43,86** | 35,60 | 53,93 | 75,32 | 55,30 | 29,16 |

**Rychlá diagnostická sada, 2D mapa téhož davu**:

| Svět | Var. | P50 | P95 | Ø | P99 | Max | 5 s | main |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| regular | C+0 | 16,57 | 19,22 | 16,70 | 32,11 | 39,93 | 25,34 | 8,52 |
| regular | D+0 | 16,56 | 21,09 | 17,31 | 48,23 | 52,78 | 27,25 | 9,52 |
| regular | D+O1 | 16,51 | 20,99 | 17,26 | 48,77 | 52,96 | 27,03 | 9,42 |
| regular | D+O2 | 16,63 | 18,67 | 16,68 | 24,53 | 42,55 | 21,84 | 8,10 |
| regular | **D** | 16,63 | **19,26** | 16,70 | 24,54 | 42,17 | 23,08 | 8,09 |
| stress | C+0 | 26,19 | 40,43 | 26,56 | 45,19 | 53,22 | 40,85 | 20,81 |
| stress | D+0 | 26,71 | **55,00** | 28,31 | 61,80 | 75,38 | 59,80 | 22,43 |
| stress | D+O1 | 26,73 | **55,81** | 28,42 | 61,90 | 70,43 | 59,89 | 22,58 |
| stress | D+O2 | 26,43 | **33,81** | 26,14 | 38,75 | 45,71 | 35,35 | 20,42 |
| stress | **D** | 26,34 | **34,24** | 26,21 | 40,70 | 53,98 | 36,99 | 20,44 |

**Kompletní produkce C, D, D, C, všechny pohledy s lidmi** (C/D; P50, P95, Ø, P99, max, nejhorší 5 s, `main_update`, ms):

| Svět | Pohled | P50 | P95 | Ø | P99 | Max | 5 s | main |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| regular | mapa | 17,28 / 17,27 | 22,10 / 21,37 | 18,23 / 18,07 | 25,29 / 23,94 | 33,88 / 34,04 | 23,86 / 22,83 | 8,37 / 8,28 |
| regular | blízký nadhled | 28,74 / 28,17 | 34,71 / 34,10 | 28,74 / 28,20 | 38,68 / 37,79 | 67,83 / 62,12 | 36,58 / 35,12 | 15,37 / 15,19 |
| regular | kabina | 24,89 / 24,93 | 29,82 / 30,07 | 25,15 / 25,15 | 34,43 / 34,55 | 62,52 / 69,33 | 31,61 / 31,73 | 14,18 / 14,17 |
| regular | řidič | 21,18 / 20,99 | 25,79 / 25,59 | 21,62 / 21,54 | 28,33 / 28,64 | 58,31 / 61,52 | 27,36 / 27,69 | 14,15 / 14,24 |
| regular | dav z očí | 19,80 / 19,84 | 24,40 / 24,55 | 20,64 / 20,72 | 27,78 / 27,49 | 61,13 / 58,49 | 26,80 / 26,44 | 14,64 / 14,66 |
| stress | mapa | 28,80 / 28,35 | **34,64 / 33,97** | 27,92 / 27,62 | 39,44 / 39,81 | 45,23 / 44,32 | 35,55 / 34,82 | 19,13 / 18,81 |
| stress | blízký nadhled | 33,06 / 32,95 | **42,08 / 42,82** | 34,89 / 35,04 | 55,17 / 54,45 | 72,96 / 74,46 | 55,06 / 54,22 | 28,22 / 28,30 |
| stress | kabina | 33,36 / 33,52 | **43,79 / 43,75** | 35,47 / 35,55 | 53,26 / 53,76 | 85,40 / 91,28 | 53,46 / 55,00 | 28,52 / 28,55 |
| stress | řidič | 33,85 / 33,68 | **47,96 / 51,82** | 36,22 / 36,49 | 55,68 / 58,30 | 73,96 / 75,46 | 58,03 / 57,68 | 29,24 / 29,50 |
| stress | dav z očí | 33,49 / 33,67 | **43,52 / 43,81** | 35,57 / 35,80 | 52,52 / 54,11 | 74,67 / 74,65 | 53,33 / 54,20 | 29,18 / 29,37 |

**Doplněk 2D mapy, produkce C, D, D, C**:

| Svět | Var. | P50 | P95 | Ø | P99 | Max | 5 s | main |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| regular | C | 16,54 | 23,68 | 16,83 | 31,71 | 46,37 | 27,66 | 9,00 |
| regular | **D** | 16,63 | **18,87** | 16,68 | 24,60 | 39,68 | 21,74 | 7,98 |
| stress | C | 26,23 | 38,67 | 26,53 | 44,54 | 50,93 | 41,29 | 20,85 |
| stress | **D** | 26,31 | **33,83** | 26,03 | 39,94 | 48,84 | 36,03 | 20,32 |

**Srovnání s A7 na `7c3c25b`** (P95 C / D, ms; staré hodnoty z [character-art-iii-a7-2026-12-08.json](benchmarks/character-art-iii-a7-2026-12-08.json)):

| Svět | Pohled | staré C / D | nové C / D | Δ D |
|---|---|---:|---:|---:|
| regular | mapa | 22,84 / 23,52 | 22,10 / 21,37 | −2,15 |
| regular | blízký nadhled | 36,33 / 36,86 | 34,71 / 34,10 | −2,76 |
| regular | kabina | 31,52 / 32,40 | 29,82 / 30,07 | −2,33 |
| regular | řidič | 27,13 / 28,19 | 25,79 / 25,59 | −2,60 |
| regular | dav z očí | 31,45 / **47,33** | 24,40 / **24,55** | **−22,78** |
| stress | mapa | 34,85 / 38,06 | 34,64 / 33,97 | −4,09 |
| stress | blízký nadhled | 46,67 / 55,44 | 42,08 / 42,82 | −12,62 |
| stress | kabina | 49,66 / 57,36 | 43,79 / 43,75 | −13,61 |
| stress | řidič | 49,27 / 57,88 | 47,96 / 51,82 | −6,06 |
| stress | dav z očí | 54,65 / **73,00** | 43,52 / **43,81** | **−29,19** |

**Rozhodnutí.** **O1 regresi na Adreno 610 odstraňuje:** v 3D davu kleslo D+0 → D+O1 z 46,60 na 24,65 ms (regular) a z 71,23 na 44,95 ms (stress); produkce D je 24,93 / 43,86 ms, tedy stejně jako C. **O2 ji odstraňuje ve 2D:** D+0 → D+O2 kleslo z 21,09 na 18,67 ms (regular) a z 55,00 na 33,81 ms (stress); produkce D je 19,26 / 34,24 ms. **Limit ale nesplňuje celý `stress`:** regular je pod 40 ms ve všech pohledech, stress mapa také, ale stress blízký nadhled, kabina, řidič a dav zůstávají nad 40 ms i v C (42–55 ms). To je zátěž scény, ne regrese rozmanitých vzhledů; produkce C a D se neliší (rozdíl P95 ≤ 0,9 ms, u řidiče jedna C běhová odchylka 44,31 ms proti druhému 51,62 ms). Výjimky: P99 a jednotlivé snímky přes 40 ms zůstávají hlavně ve stress (max 45–91 ms); nejhorší 5s okna regular jsou pod 40 ms, ve stress nad 40 u čtyř pohledů. Vozidla: regular auta ≈ 9,2 tis., vlaky ≈ 1,59 tis.; stress auta ≈ 31,8–32,1 tis., vlaky ≈ 2,8 tis. jednotek.

### Galaxy Tab A7 – příkazy pro opakování

Tablet `R9TR30LB53J` (Samsung SM-T500, Adreno 610, OpenGL ES 3.2 Compatibility); limit **P95 ≤ 40 ms**. APK je stejný jako výše; první běh ho nainstaluje, další použijí `-ReuseInstalled`. Vždy `-KeepInstalled`, `-Device R9TR30LB53J`, jen SDK adb. Logy a summary do `%TEMP%\vlacky-cha3-final\a7`.

```powershell
$apk = "$env:TEMP\vlacky-cha3-final\cha3-final-8ba046c-benchmark.apk"
$dev = 'R9TR30LB53J'
$log = "$env:TEMP\vlacky-cha3-final\a7"

# (a) Rychlá diagnostická sada: regular i stress, 3D dav z očí i 2D mapa,
#     C+0, D+0, D+O1, D+O2 a produkce D (bez přípony = O1+O2), střídané pořadí.
.\tools\character-variants-android.ps1 -Device $dev -Apk $apk -KeepInstalled `
    -Set Quick -QuickViews crowd,crowd_2d -Fixtures regular,stress `
    -Variants C+0,D+0,D+O1,D+O2,D -Repeats 2 -LogRoot $log

# (b) Kompletní srovnání produkce C, D, D, C, všechny pohledy s lidmi, regular i stress.
.\tools\character-variants-android.ps1 -Device $dev -Apk $apk -KeepInstalled -ReuseInstalled `
    -Set Full -Fixtures regular,stress -Variants C,D,D,C -Repeats 1 -LogRoot $log

# (b) doplněk 2D mapy (Full ji neobsahuje): tentýž dav na mapě, produkce C, D, D, C.
.\tools\character-variants-android.ps1 -Device $dev -Apk $apk -KeepInstalled -ReuseInstalled `
    -Set Quick -QuickViews crowd_2d -Fixtures regular,stress -Variants C,D,D,C -Repeats 1 -LogRoot $log
```

Wrapper vypíše `Summary:` s cestou k `mobile-*.json`; v něm jsou pro každý běh a pohled `p50_ms`, `p95_ms`, `p99_ms`, `mean_ms`, `main_update_ms`, `render_phase_ms`, draw calls, unikátní meshe a ujeté vzdálenosti. Srovnávej **P95, průměr a `main_update`** s [character-art-iii-a7-2026-12-08.json](benchmarks/character-art-iii-a7-2026-12-08.json) (revize `7c3c25b`, APK sha256 `8D7D6CCF…D21DD36`): v regular davu z očí bylo C 31,5 / D 47,3 ms, ve stress davu C 54,6 / D 73,0 ms. Na novém APK s O1/O2 se očekává D blízko C a pod 40 ms; dosavadní G73 výsledky to podporují, ale A7 to musí potvrdit. Pokud bude A7 připojen během práce, měření se spustí těmito příkazy a výsledky se doplní do tohoto dokumentu a JSONu.
