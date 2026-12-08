# Character Art III – vizuální prototyp rozmanitosti postaviček

Datum: 2026-12-08
Větev: `experiment/character-art-iii`, výchozí revize `57a4ff5`
Stav: **vizuální prototyp a technické podklady; čeká na výtvarné posouzení uživatele.** Produkční ukládání vzhledu, testy uložení/načtení a měření na tabletu nejsou součástí tohoto milníku.

## Cíl

Skupiny lidí mají působit pestře a přirozeně, ne jako stejné figurky lišící se jen barvou, a přitom zůstat výtvarně jednotné ve stylu C z Character Art II. Model člověka se proto staví z předem sladěného katalogu **18 vzhledů**; každý vzhled je pevná n-tice účesu, barvy vlasů, pleti, oblečení, obličejového detailu a doplňků. Vzhled 0 je současná C a zůstává beze změny.

Rozsah: 3D model, dočasné napojení `look` do pohledu, 2D náhled, deterministická funkce `look_for_seed_v1`, porovnání A/B, renderované montáže, PC čísla, testy a tato studie. Mimo rozsah: nové role a chování, animace, zvířátka, sezónní oblečení, změny výšek a proporcí, změna formátu uložení, tablet.

## Katalog vzhledů

Katalog je v `scripts/view3d/person_looks.gd`. Pořadí je **append-only**: uložený index se nesmí přečíslovat, nové vzhledy se přidávají jen na konec.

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

- **Look 0 = původní C.** `person_model.gd` se pro `look == 0` vrací původní cestou `_near` / `_far`; golden test modelu C prošel beze změny čísel (2 224 / 410 / 72 trojúhelníků, s čepicí 2 332 / 470 / 95).
- **Look > 0** staví ze sdílených dílů: účesy (`_hair_shell` s jinou linií vlasů, culíky, drdol, delší prameny), dvoubarevná malba vlasů, pleti, pět střihů oblečení (kabátek, svetřík, laclové kalhoty, šaty, vesta), obličeje (zvednuté obočí, knírek, krátké vousy), brýle a pokrývky. Stále jeden sloučený mesh, jedna plocha, jeden sdílený vertex materiál, žádný nový shader ani kreslicí průchod.
- **Výška a rozměry:** chodidla na `y = 0`, pohled +X, výška těla a hlavy shodná s C. Bez čepice je nejvyšší vzhled 0,5799 m; hranice auta 0,585 m je dodržená (5,1 mm). Drdol je vzadu/na zátylku, culíky níž, kloboučky a čepice ploché.
- **LOD:** LOD 0 a 1 drží oblé tvary, LOD 2 levné tělo, kulatou hlavu s vlasy a nejvýraznější siluetu (sukně, culíky, drdol, delší vlasy, pokrývka). Drobnosti (brýle, knírek, pruhy, kapsička, batůžek) v dálce mizí. Prahy `CHARACTER_NEAR = 70 px`, `CHARACTER_MEDIUM = 25 px` a hystereze jsou beze změny.
- **Vánoční čepice** nahrazuje kšiltovku, klobouček i železničářskou čepici; s žádnou z nich se nekombinuje. Sedí na drdolu i culících ve všech LOD. Pro katalogové looky má LOD 1 čtyřsegmentovou variantu a LOD 2 bez bambule, aby se vešla do rozpočtu; look 0 používá původní čepici.
- **Cache:** `ModelLOD.mesh()` / `character()` / `still_person()` mají klíč rozšířený o `look` jen u člověka. Šablony se stavějí líně pro skutečně použité kombinace (look × barva × LOD × vánoce), sdílejí se mezi postavami a `character()` představí všechny tři LOD najednou, takže přepnutí LOD jen vymění mesh. Králík a sněhulák jsou beze změny.
- **Normalizace:** `PersonLooks.normalize()` převádí záporný nebo mimořádný index na 0. Používá se v `Cargo.look`, v klíči `ModelLOD.mesh()` a ve 2D, takže neplatný index nevytvoří druhou šablonu a 2D/3D se nerozejdou.
- **Dočasné napojení:** `cargo.look` (výchozí 0) → `PayloadPose.look` → `PayloadLook.look` a styl → model. `look` se **neukládá**, `world_store.VERSION` ani formát světa se nemění; hra se chová jako dřív (všichni look 0). Snímací nástroj nastavuje `look` přímo.
- **2D:** `CharacterArt.draw_character(..., look := 0)` kreslí odpovídající pleť, siluetu vlasů, šaty/lacláče/vestu, pokrývku a brýle. Look 0 je původní kresba beze změny.

Soubory: `scripts/view3d/person_looks.gd` (nový katalog), `scripts/view3d/person_model.gd`, `scripts/view3d/character_models.gd`, `scripts/view3d/model_lod.gd`, `scripts/view3d/world_view.gd`, `scripts/world_state.gd`, `scripts/cargo.gd`, `scripts/character_art.gd`, `scripts/view3d/actors.gd`, `tests/character_lod_checks.gd`, `tools/character_art_iii_capture.gd`, `tools/character_art_iii_2d.gd`. Katalog bude v produkci sdílený 2D, 3D i ukládáním, takže pak patří mimo `scripts/view3d/`; v prototypu zůstává kvůli minimálnímu zásahu.

## Porovnání A a B

**A – omezený katalog hotových vzhledů (zvolený směr).** 18 předem sladěných sad; díly se sdílejí, ale kombinace jsou pevné. Cache je shora omezená: 18 looků × 5 barev × 3 LOD × 2 stavy čepice = **540 šablon**. Při průměru ≈ 39,7 kB geometrie na šablonu (7,47 MB / 188 šablon v měřicí scéně) je strop ≈ **21,5 MB** geometrie. Stavba jednoho looku ve všech LOD trvá 5,4–6,6 ms (průměr 5,9 ms, se zapnutou čepicí); 90 kombinací look × barva by bylo ≈ 0,53 s.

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
- **Referenční přepínač:** statická volba `PersonLookAssign.reference_only` (neukládá se) mapuje při zobrazení všechny osoby na look 0 ve 2D i 3D, včetně cestujících ve vozidlech, na loďkách a `still_person`; uložená data zůstávají beze změny. Zapíná se argumentem příkazové řádky `--character-reference` (např. z `tools/experiment-3d.ps1 -ReferencePeople`); na Androidu lze stejnou statickou volbu nastavit v benchmarkovém vstupu, žádost o variantu se do JSON requestu zatím nepřenáší.
- **Měření migrace** (`tools/look_migration_probe.gd`, světy `regular`/`stress` a umělé řady): očekávaná shoda dvou nezávislých vzhledů podle vah je 49/729 ≈ **6,72 %**. Na nástupišti 256 postav stejné barvy vyšlo 17/255 sousedních shod = **6,67 %**, všech 18 looků zastoupeno. Ve „vagonu“ 64 zcela shodných záznamů (stejná barva, pozice i rodič) dalo s indexem 4/63 = **6,35 %**, bez indexu 63/63 = **100 %**; index v seedu je proto potřeba. Reálné fixtury `regular`/`stress` mají po 12 osobách a 7 vzhledech; s doplněnou herní scénou (`gameplay`) má `regular` 28 osob a 13 vzhledů, `stress` 72 osob a všech 18 vzhledů (nejčastější 11×, nejvzácnější 1×), ve skupinách shodného rodiče 0 ze 4 sousedních shod. Pevné migrační vektory vzorku (barva 0,2/0,7/0,3, pozice 100/200, nástupiště 0): index 0→1, 1→4, 7→17, 42→0.
- **Testy:** `Saving` 433/433 (ukládání, migrace stejného souboru, nezávislost pořadí, neplatné hodnoty, počítadlo, historie, reset, referenční režim), `Cargo` 96/96 (nové postavy dostanou seed 0, 1, 2…, barva a nástup/výstup vzhled nemění) a `view` 1895/1895 (uložený look se dostane do modelu; stará kontrola „look se neukládá“ změněna na kontrolu uložené hodnoty 4).

## Trojúhelníky a výšky

Sloučený mesh, jedna plocha, sdílený vertex materiál; rozpočty LOD 0 ≤ 2 500, LOD 1 ≤ 500, LOD 2 ≤ 100, vše včetně doplňků a vánoční čepice. Hodnoty po doladění v2 z `tools/character_art_iii_capture.gd --measure`. Původní hodnoty prototypu jsou v `work/benchmarks/character-art-iii-2026-12-08.json`.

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

Stejná scéna: nástupiště s 26 postavami (20 na nástupišti, 6 na chodníku), tři vagony, autobus, auto a loďka; simulace zastavená, `model_lod_enabled = true`, 960×720, MSAA 2×, Compatibility/OpenGL na RTX 4060 Laptop. Měřeno v `tools/character_art_iii_capture.gd`; manifest `work/benchmarks/character-art-iii-2026-12-08.json`.

| Scéna | Draw calls | Primitiva | Unikátní meshe | Materiály | Šablony osob | Geometrie šablon |
|---|---:|---:|---:|---:|---:|---:|
| rozmanité looky | 291 | 144 458 | 35 | 1 | 188 | 7 468 520 B |
| stejná scéna, samé C | 291 | 138 385 | 14 | 1 | 188 (cache po rozmanité) | 7 468 520 B |

Draw calls jsou shodné, protože každá postava zůstává jeden mesh instance s jedním materiálem. Rozdíl primitiv +6 073 (+4,4 %) odpovídá bohatší geometrii katalogu. Cold all-C varianta má nejvýš 5 barev × 3 LOD = 15 šablon, tedy přibližně 0,6 MB geometrie.

**Růst cache** (simulace, seedované looky, barvy `TRAIN_COLORS`, se zapnutou čepicí):

| Postav | Šablony osob | Geometrie |
|---:|---:|---:|
| 10 | 30 | 1,18 MB |
| 50 | 126 | 5,00 MB |
| 200 | 252 | 10,02 MB |
| 400 | 264 | 10,50 MB |

Cache saturuje u 18 × 5 × 3 = 270 kombinací; při 400 postavách už další postavy nové šablony nepřidávají. Tabulka platí pro **jeden stav čepice** (měřeno se zapnutou čepicí); se dvěma stavy je strop 540. Cache `ModelLOD.templates` se mezi světy nečistí, takže strop je pevný i po přepnutí světa ve stejné instanci pohledu.

**Časy:** stavba šablon všech tří LOD jednoho looku 5,4–6,6 ms (průměr 5,9 ms, 18 looků, se čepicí). První příprava 3D světa na dvou studených pohledech: **103,97 ms** se samými C a **227,31 ms** s rozmanitou skupinou (rozdíl ≈ 123 ms; jeden běh, bez opakování, na PC). Nejde o potvrzený rozdíl pro tablet, jen o orientační cenu stavby šablon.

**Barevná varianta:** plná stavba 18 looků × 3 LOD = **99,67 ms** (5,54 ms na look); kopie hotových polí vertex barev s náhradou přesné barvy oblečení = **3,47 ms** (0,19 ms na look), tedy ≈ 29× levnější. Kopie mění jen přesnou základní barvu; odvozené odstíny (kalhoty, lemy, stínování) by v produkci potřebovaly masku nebo mapu odstínů, takže číslo je dolní odhad.

## Rizika produkční fáze

- **Hromadná stavba šablon je drahá.** Jedna kombinace look × barva × LOD × čepice stojí 5,4–6,6 ms na PC; přepnutí Vánoc nebo studená příprava staví všechny právě použité kombinace v jednom snímku. První příprava roste na PC ze 104 na 227 ms, na Galaxy Tab A7 lze čekat několikanásobek. Pro 400 unikátních lidí by jen šablony byly řádově sekundy.
- **Navržené opatření:** geometrii stavět jednou na look × LOD × čepici a barevné varianty vytvářet kopií pole vertex barev s náhradou barvy oblečení, bez nové stavby tvarů. Naměřená kopie je ≈ 29× levnější než plná stavba, ale musí řešit i odvozené odstíny (masku oblečení). Alternativa je rozložit stavbu do několika snímků nebo předehřátí během přípravy světa.
- **Cache roste do pevného stropu** 18 × 5 × 3 × 2 = 540 šablon (≈ 21,5 MB geometrie) a mezi světy se nečistí. To je záměrně bezpečné, ale znamená trvalou paměťovou rezervu; tabulka růstu výše platí pro jeden stav čepice.
- **Umístění katalogu:** `person_looks.gd` bude sdílený 2D, 3D i ukládáním, takže v produkci patří mimo `scripts/view3d/` (např. `scripts/person_looks.gd`). V prototypu zůstává na místě, aby se neměnily cesty ani `.uid`.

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

- `tests/run.ps1 -Suite view`: **1895 kontrol, 0 selhání, 18,1 s**.
- `tests/run.ps1 -Suite station_placement`: **43 kontrol, 0 selhání, 3,1 s**.
- `tests/run.ps1 -Profile Full`: **6914 kontrol, 0 selhaných sad, 83,2 s** na předchozím stavu `961e3fa`; po reviewních úpravách se znovu pouští jen `view` a `station_placement`, protože se nezměnilo nic mimo postavičky.
- Golden look 0: stávající test C prošel beze změny čísel. Nové kontroly: rozpočty všech 18 looků ve všech LOD s/bez čepice; jedna plocha a vertex materiál; chodidla na zemi; výška ≤ 0,585 m bez čepice; přesná barva oblečení na hrudi (aspoň 1 přesný vertex v předním pruhu u LOD 1, aspoň 2 u LOD 0/2; test nekontroluje každý trojúhelník plochy); stabilita výšky a obrysu napříč LOD; sdílení šablon pro stejný look+barvu a odlišnost jiného looku; konkrétní volání přidá právě jednu šablonu, opakování a neplatný index ne; skutečné přepnutí LOD přes `_head` s `character_look`; přepnutí Vánoc přes `_sync_payloads`; `still_person` s lookem > 0; `look_for_seed_v1` se zmrazenými vektory a rozložením; normalizace záporného/mimořádného indexu; 2D kresba všech looků a odlišnost od looku 0; čepice nahrazuje pokrývku; runtime `look` se dostane do modelu a zůstane mimo save data.

## Otevřené body a co čeká na schválení

1. **Výtvarné posouzení uživatele:** 18 vzhledů, jejich poměr, paleta, četnost doplňků a čitelnost ve skupině. Rozhoduje uživatel, ne agent.
2. **Produkční ukládání vzhledu:** implementovat `look` do `world_store` a `history_state` včetně `look_counter` ve snapshotu Zpět/Znovu, testy uložení/načtení, migrace starých světů a chování při kopírování (dnes žádné není). `world_store.VERSION` podle návrhu není nutné zvyšovat.
3. **Staré světy:** zvolit, zda chybějící `look` odvodit z obsahu (návrh výše), nebo staré světy nechat jako samé C. Odvození mění vzhled existujících světů, proto je to rozhodnutí uživatele.
4. **A/B na Galaxy Tab A7:** tento milník tablet neměří; po schválení vzhledu změřit `gameplay` `regular`/`stress` proti `main` a ověřit cenu 18 looků a cache. Moto G73 zůstává otevřené jako u CA II.
5. **Vánoční čepice v autě:** známé omezení C (clearance −0,041 m) zůstává; nižší varianta pro auto není implementovaná. Non-Christmas vzhledy jsou pod stropem.
6. **Lavička a hřiště:** renderovány nejsou (volitelné); kotvy se nemění.
7. **LOD 2 obličej:** nemá oči ani ústa (zděděné z C), takže zblízka vypadá jako hladká hlava; ve vzdálenosti je to záměr. Pokud bude vadit, je to samostatné rozhodnutí o rozpočtu LOD 2.
8. **2D náhled:** je záměrně jednoduchý; detaily jako knírek a brýle jsou jen náznak. Případný plný redesign 2D není součástí.
