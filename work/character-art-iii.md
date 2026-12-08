# Character Art III – vizuální prototyp rozmanitosti postaviček

Datum: 2026-12-08
Větev: `experiment/character-art-iii`, výchozí revize `57a4ff5`
Stav: **vizuální prototyp a technické podklady; čeká na výtvarné posouzení uživatele.** Produkční ukládání vzhledu, testy uložení/načtení a měření na tabletu nejsou součástí tohoto milníku.

## Cíl

Skupiny lidí mají působit pestře a přirozeně, ne jako stejné figurky lišící se jen barvou, a přitom zůstat výtvarně jednotné ve stylu C z Character Art II. Model člověka se proto staví z předem sladěného katalogu **18 vzhledů**; každý vzhled je pevná n-tice účesu, barvy vlasů, pleti, oblečení, obličejového detailu a doplňků. Vzhled 0 je současná C a zůstává beze změny.

Rozsah: 3D model, dočasné napojení `look` do pohledu, 2D náhled, deterministická funkce `look_for_seed`, porovnání A/B, renderované montáže, PC čísla, testy a tato studie. Mimo rozsah: nové role a chování, animace, zvířátka, sezónní oblečení, změny výšek a proporcí, změna formátu uložení, tablet.

## Katalog vzhledů

Katalog je v `scripts/view3d/person_looks.gd`. Pořadí je **append-only**: uložený index se nesmí přečíslovat, nové vzhledy se přidávají jen na konec.

| # | Vzhled / archetyp | Účes | Vlasy | Pleť | Oblečení | Obličej | Doplňky |
|---:|---|---|---|---|---|---|---|
| 0 | C, malovaná hračka | krátký C | hnědá | světlá C | kabátek C | C | – |
| 1 | kluk | pěšinka | světlá | světlá C | svetřík | zvednuté obočí | kšiltovka |
| 2 | děvče | culíky | hnědá | velmi světlá | šaty | C | – |
| 3 | mladý muž | pěšinka | tmavě hnědá | střední | vesta | zvednuté obočí | – |
| 4 | mladá žena | delší vlasy | tmavě hnědá | světlá C | šaty | C | šátek |
| 5 | dědeček | krátký C | šedivá | světlá C | vesta | knírek | brýle |
| 6 | babička | drdol | šedivá | velmi světlá | šaty | C | brýle, šátek |
| 7 | turista | rozcuchaný | světlá | střední | svetřík | zvednuté obočí | kšiltovka, batůžek |
| 8 | železničář | pěšinka | tmavě hnědá | střední | vesta | knírek | železničářská čepice |
| 9 | kluk s batohem | krátký C | světlá | velmi světlá | laclové kalhoty | C | batůžek |
| 10 | holčička | culíky | zrzavá | světlá C | svetřík | C | brýle |
| 11 | mladík | rozcuchaný | tmavě hnědá | tmavší | laclové kalhoty | zvednuté obočí | kšiltovka |
| 12 | slečna | delší vlasy | světlá | velmi světlá | šaty | zvednuté obočí | klobouček |
| 13 | strejda | krátký C | zrzavá | střední | kabátek C | knírek | – |
| 14 | teta | drdol | hnědá | světlá C | svetřík | C | šátek |
| 15 | školák | pěšinka | hnědá | tmavší | kabátek C | C | kšiltovka |
| 16 | dívka | delší vlasy | hnědá | střední | laclové kalhoty | C | – |
| 17 | pán | krátký C | šedivá | tmavší | vesta | krátké vousy | klobouček |

Pleti: `efc695` (C), `f3d4ae`, `d29b6d`, `9f6a47`. Vlasy: `7a4f33`, `3e2a1d`, `c69254`, `a4542f`, `9b958d`. Doplňkové barvy jsou z malé tlumené palety (`c9584a`, `3f6f8a`, `d8a441`, `4f7f64`, `7a5c8f`, `efe3c8`, `5b4636`, `2f4f6f`, `b9754f`) a ladí vedle všech pěti `TRAIN_COLORS`. Hlavní plocha oblečení na hrudi zůstává přesně `person_color`; u laclových kalhot je to náprsník, u šatů živůtek, u vesty základ pod vestou.

## Technické řešení

- **Look 0 = původní C.** `person_model.gd` se pro `look == 0` vrací původní cestou `_near` / `_far`; golden test modelu C prošel beze změny čísel (2 224 / 410 / 72 trojúhelníků, s čepicí 2 332 / 470 / 95).
- **Look > 0** staví ze sdílených dílů: účesy (`_hair_shell` s jinou linií vlasů, culíky, drdol, delší prameny), dvoubarevná malba vlasů, pleti, pět střihů oblečení (kabátek, svetřík, laclové kalhoty, šaty, vesta), obličeje (zvednuté obočí, knírek, krátké vousy), brýle a pokrývky. Stále jeden sloučený mesh, jedna plocha, jeden sdílený vertex materiál, žádný nový shader ani kreslicí průchod.
- **Výška a rozměry:** chodidla na `y = 0`, pohled +X, výška těla a hlavy shodná s C. Bez čepice je nejvyšší vzhled 0,5799 m; hranice auta 0,585 m je dodržená (5,1 mm). Drdol je vzadu/na zátylku, culíky níž, kloboučky a čepice ploché.
- **LOD:** LOD 0 a 1 drží oblé tvary, LOD 2 levné tělo, kulatou hlavu s vlasy a nejvýraznější siluetu (sukně, culíky, drdol, delší vlasy, pokrývka). Drobnosti (brýle, knírek, pruhy, kapsička, batůžek) v dálce mizí. Prahy `CHARACTER_NEAR = 70 px`, `CHARACTER_MEDIUM = 25 px` a hystereze jsou beze změny.
- **Vánoční čepice** nahrazuje kšiltovku, klobouček i železničářskou čepici; s žádnou z nich se nekombinuje. Sedí na drdolu i culících ve všech LOD. Pro katalogové looky má LOD 1 pětisegmentovou variantu a LOD 2 bez bambule, aby se vešla do rozpočtu; look 0 používá původní čepici.
- **Cache:** `ModelLOD.mesh()` / `character()` / `still_person()` mají klíč rozšířený o `look` jen u člověka. Šablony se stavějí líně pro skutečně použité kombinace (look × barva × LOD × vánoce), sdílejí se mezi postavami a `character()` představí všechny tři LOD najednou, takže přepnutí LOD jen vymění mesh. Králík a sněhulák jsou beze změny.
- **Dočasné napojení:** `cargo.look` (výchozí 0) → `PayloadPose.look` → `PayloadLook.look` a styl → model. `look` se **neukládá**, `world_store.VERSION` ani formát světa se nemění; hra se chová jako dřív (všichni look 0). Snímací nástroj nastavuje `look` přímo.
- **2D:** `CharacterArt.draw_character(..., look := 0)` kreslí odpovídající pleť, siluetu vlasů, šaty/lacláče/vestu, pokrývku a brýle. Look 0 je původní kresba beze změny.

Soubory: `scripts/view3d/person_looks.gd` (nový katalog), `scripts/view3d/person_model.gd`, `scripts/view3d/character_models.gd`, `scripts/view3d/model_lod.gd`, `scripts/view3d/world_view.gd`, `scripts/world_state.gd`, `scripts/cargo.gd`, `scripts/character_art.gd`, `scripts/view3d/actors.gd`, `tests/character_lod_checks.gd`, `tools/character_art_iii_capture.gd`, `tools/character_art_iii_2d.gd`.

## Porovnání A a B

**A – omezený katalog hotových vzhledů (zvolený směr).** 18 předem sladěných sad; díly se sdílejí, ale kombinace jsou pevné. Cache je shora omezená: 18 looků × 5 barev × 3 LOD × 2 stavy čepice = **540 šablon**. Při průměru ≈ 39,7 kB geometrie na šablonu (7,47 MB / 188 šablon v měřicí scéně) je strop ≈ **21,5 MB** geometrie. Stavba jednoho looku ve všech LOD trvá 5,0–7,0 ms (průměr 5,8 ms, se zapnutou čepicí); 90 kombinací look × barva by bylo ≈ 0,52 s.

**B – volné kombinování vlastností.** 6 účesů × 5 barev vlasů × 4 pleti × 5 oblečení × 4 obličeje × 7 doplňků = **16 800 vzhledů**; s 5 barvami oblečení, 3 LOD a 2 stavy čepice je to 504 000 šablon, tedy při stejném průměru ≈ **20 GB** geometrie. I s omezením na skutečně použité postavy roste cache lineárně s populací: 400 unikátních lidí ≈ 2 400 šablon ≈ 95 MB, 2 000 lidí ≈ 12 000 šablon ≈ 476 MB. Stavba 400 unikátních looků by byla ≈ 2,3 s, 2 000 ≈ 11,6 s jen za šablony. Přibývá riziko divných kombinací (vousy + culíky + klobouček) a horší výtvarná jednota.

**Doporučení:** katalog A sestavený ze sdílených dílů B. Drží výtvarnou jednotu, paměť i čas přípravy a rozšiřuje se přidáním dalšího hotového vzhledu na konec. Volné kombinování by potřebovalo vlastní pool a cap, tedy v podstatě jinou formu katalogu.

## Determinismus a návrh ukládání (zatím neimplementováno)

`PersonLooks.look_for_seed(seed: int) -> int` je čistá funkce: vlastní 32bitový celočíselný mix (bez globálního RNG a bez `hash()` enginu) a vážený výběr z katalogu. Váhy 1–3 zvýhodňují všednější vzhledy, konkrétní archetypy jsou vzácnější. Na 5 000 seedech byly zastoupeny všechny looky,minimum 169 (pán) a maximum 572 (děvče); stejný seed vrací vždy stejný index, i pro záporné hodnoty. Test je v `tests/character_lod_checks.gd`.

**Ukládání:** identity postaviček v save formátu neexistují. `PayloadPose.id` je jen `get_instance_id()` a náklad se ukládá pořadím pole `world._cargo`, proto se vzhled musí uložit k záznamu nákladu, ne odvozovat z pořadí.

- **Nový nepovinný klíč záznamu nákladu: `"look": int`.** Je to přímo index do append-only katalogu; jednodušší a stabilnější než seed. Pro diagnostiku lze volitelně přidat `"look_seed": int`, ale rozhodující je `look`.
- **Nové postavičky:** světové počítadlo `look_counter` (nepovinný klíč světa, výchozí 0). Při vytvoření postavičky `look = look_for_seed(look_counter++)`; výsledek se uloží jako `look`. Po načtení se počítadlo obnoví; chybí-li, inicializuje se alespoň na počet existujícího nákladu, aby nové postavy nezačínaly stejnou řadou.
- **Staré světy:** záznam bez `look` dostane stabilní seed z obsahu: druh postavy, barva, kvantovaná uložená pozice, typ rodiče a jeho index/seat (ground, station, wagon, bus, auto, loď, dům, hřiště, zahrada). Nepoužívá se pořadí v poli, takže načtení nezávisí na pořadí. Z výsledku se vezme `look_for_seed`. Při dalším uložení se `look` zapíše. Pokud by měl starý svět zůstat doslova jako dřív (samé C), stačí u chybějícího klíče použít 0; to je rozhodnutí k schválení.
- **Zpět/Znovu:** `history_state.capture` přidá `look` k záznamu nákladu a `apply` ho obnoví. Uzel nákladu při Zpět/Znovu zůstává stejný, ale explicitní pole je levné a chrání budoucí změny.
- **Nástup/výstup z vozidel:** `look` je na uzlu `Cargo`, takže cestuje s postavičkou mezi nástupištěm, vagonem, autem, autobusem i loďkou; `PayloadPose.look` se čte při každé synchronizaci. Žádná zvláštní větev není potřeba.
- **Kopie postaviček:** hra dnes žádné uzly nákladu nekopíruje; `world._cargo.duplicate()` je jen iterace. Pokud v budoucnu kopírování vznikne, musí přenést i `look` (a případný `look_seed`).
- **2D/3D:** obě cesty používají stejný index; 2D má `look` jako volitelný parametr s výchozí 0.
- **Rozšíření katalogu:** jen přidávat na konec. Stávající indexy se nikdy nepřečíslují; neplatný index z budoucí verze se při načtení ošetří jako 0 (nebo odvozením), nikdy se nevyhodí celý svět.
- **`world_store.VERSION`:** **není nutné zvyšovat.** Jde o nepovinný klíč v záznamu nákladu a nepovinné světové počítadlo; starší loader neznámé klíče ignoruje, novější loader chybějící klíč odvodí. Zvýšení by bylo potřeba jen při změně významu existujících polí nebo při povinném formátu.

## Trojúhelníky a výšky

Sloučený mesh, jedna plocha, sdílený vertex materiál; rozpočty LOD 0 ≤ 2 500, LOD 1 ≤ 500, LOD 2 ≤ 100. Hodnoty z `tools/character_art_iii_capture.gd --measure` (`work/benchmarks/character-art-iii-2026-12-08.json`).

| # | Vzhled | L0 | L0+čepice | L1 | L1+čepice | L2 | L2+čepice | Max. výška bez čepice |
|---:|---|---:|---:|---:|---:|---:|---:|---:|
| 0 | C | 2 224 | 2 332 | 410 | 470 | 72 | 95 | 0,5799 |
| 1 | kluk | 2 097 | 2 160 | 443 | 450 | 92 | 87 | 0,5750 |
| 2 | děvče | 2 256 | 2 400 | 434 | 490 | 84 | 99 | 0,5723 |
| 3 | mladý muž | 2 031 | 2 160 | 399 | 446 | 80 | 95 | 0,5723 |
| 4 | mladá žena | 2 316 | 2 460 | 430 | 486 | 80 | 95 | 0,5723 |
| 5 | dědeček | 2 140 | 2 248 | 402 | 446 | 80 | 95 | 0,5799 |
| 6 | babička | 2 340 | 2 484 | 430 | 486 | 80 | 95 | 0,5723 |
| 7 | turista | 2 170 | 2 212 | 468 | 460 | 92 | 87 | 0,5750 |
| 8 | železničář | 2 165 | 2 208 | 451 | 446 | 100 | 95 | 0,5750 |
| 9 | kluk s batohem | 2 192 | 2 300 | 432 | 476 | 76 | 91 | 0,5799 |
| 10 | holčička | 2 128 | 2 272 | 406 | 462 | 84 | 99 | 0,5723 |
| 11 | mladík | 2 206 | 2 248 | 474 | 466 | 96 | 91 | 0,5750 |
| 12 | slečna | 2 298 | 2 376 | 458 | 486 | 100 | 95 | 0,5760 |
| 13 | strejda | 2 272 | 2 380 | 390 | 434 | 72 | 87 | 0,5799 |
| 14 | teta | 2 132 | 2 276 | 402 | 458 | 80 | 95 | 0,5723 |
| 15 | školák | 2 269 | 2 332 | 427 | 434 | 92 | 87 | 0,5750 |
| 16 | dívka | 2 152 | 2 296 | 418 | 474 | 84 | 99 | 0,5723 |
| 17 | pán | 2 206 | 2 248 | 430 | 446 | 100 | 95 | 0,5799 |

Maxima: LOD 0 s čepicí 2 484 (babička), LOD 1 s čepicí 486, LOD 2 bez čepice 100 a s čepicí 99. Vše je v rozpočtu. LOD 2 má někdy s čepicí méně trojúhelníků než bez ní, protože čepice nahradí pokrývku a ztratí bambuli.

**Výška a vozidla:** bez čepice je maximum 0,5799 m, tedy 5,1 mm pod stropem auta (0,585 m). V autobusu je nad hlavou 0,148 m. V autě naměřeno 0,005–0,008 m; v zimě s vánoční čepicí je clearance **−0,041 m** (čepice prochází střechou). To je zděděné omezení C z CA II, ne novinka katalogu; nižší varianta čepice pro auto není v prototypu implementovaná. Vánoční čepice na katalogových lookech dosahuje 0,7095 m v LOD 0/1 a 0,6711 m v LOD 2 (bez bambule); look 0 má v LOD 2 původních 0,7111 m.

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

Cache saturuje u 18 × 5 × 3 = 270 kombinací; při 400 postavách už další postavy nové šablony nepřidávají. To je hlavní paměťový rozdíl proti B.

**Časy:** stavba šablon všech tří LOD jednoho looku 5,0–7,0 ms (průměr 5,8 ms, 18 looků, se čepicí). První příprava 3D světa na dvou studených pohledech: **103,97 ms** se samými C a **227,31 ms** s rozmanitou skupinou (rozdíl ≈ 123 ms; jeden běh, bez opakování, na PC). Nejde o potvrzený rozdíl pro tablet, jen o orientační cenu stavby šablon.

## Snímky

Surová PNG jsou jen v `%TEMP%\vlacky-character-art-iii\raw-final4\`; v repozitáři jsou zmenšené JPG v `work/character-art-iii/`. Všechny 3D záběry používají stejné světlo, letní prostředí (kromě zimní kontroly), `view.model_lod_enabled = true` a stejnou kameru pro srovnávané dvojice.

- [contact-sheet-front.jpg](character-art-iii/contact-sheet-front.jpg) – všech 18 vzhledů zepředu, LOD 0, popisky indexů
- [contact-sheet-back.jpg](character-art-iii/contact-sheet-back.jpg) – tytéž zezadu
- [contact-sheet-three-quarter.jpg](character-art-iii/contact-sheet-three-quarter.jpg) – tytéž ze tří čtvrtin
- [details.jpg](character-art-iii/details.jpg) – účesy (culíky, delší vlasy, drdol), batůžek, čepice, vesta, brýle a knírek
- [lod-compare.jpg](character-art-iii/lod-compare.jpg) – LOD 0 / 1 / 2 vedle sebe pro looky 2, 6, 8, 12 a 17
- [platform-diverse.jpg](character-art-iii/platform-diverse.jpg) – nástupiště s 20 různorodými postavami a 6 na chodníku
- [platform-uniform.jpg](character-art-iii/platform-uniform.jpg) – stejná scéna, stejné barvy a pozice, všechny look 0
- [platform-compare.jpg](character-art-iii/platform-compare.jpg) – obě varianty vedle sebe
- [walkway.jpg](character-art-iii/walkway.jpg) – skupina na chodníku
- [figure-eye.jpg](character-art-iii/figure-eye.jpg) – pohled z očí jiné postavičky ve výšce 0,46 m
- [vehicles.jpg](character-art-iii/vehicles.jpg) – autobus, auto, vagon a loďka
- [wagon.jpg](character-art-iii/wagon.jpg), [bus.jpg](character-art-iii/bus.jpg), [car.jpg](character-art-iii/car.jpg), [boat.jpg](character-art-iii/boat.jpg) – jednotlivé vozy
- [2d-looks.jpg](character-art-iii/2d-looks.jpg) – 2D náhled všech 18 vzhledů se stejnými indexy
- [christmas.jpg](character-art-iii/christmas.jpg) – vánoční čepice na culících, drdolu, železničářské čepici a klobouku, včetně auta
- [winter.jpg](character-art-iii/winter.jpg) – kontrolní záběr skupiny v zimě
- [nolod.jpg](character-art-iii/nolod.jpg) – režim `model_lod_enabled = false`
- [measure.jpg](character-art-iii/measure.jpg) – široký měřicí záběr rozmanité vs. samé C

## Roční období a LOD

Postavy se podle rozhodnutí z CA II vzhledem s ročním obdobím nemění; sníh řeší prostředí, ne oblečení. Vánoční čepice je samostatný režim.

| | Zima | Jaro | Léto | Podzim | LOD |
|---|---|---|---|---|---|
| 3D | stejná geometrie a barvy, kontrolní render skupiny | stejné, nerenderováno | stejné, všechny záběry | stejné, nerenderováno | 0 / 1 / 2, render |
| 2D | stejná kresba, náhled | stejná | stejná | stejná | – |

## Testy

- `tests/run.ps1 -Suite view`: **1844 kontrol, 0 selhání, 18,4 s**.
- `tests/run.ps1 -Suite station_placement`: **43 kontrol, 0 selhání, 3,2 s**.
- `tests/run.ps1 -Profile Full`: **6914 kontrol, 0 selhaných sad, 84,5 s** (`view` v něm 19,4 s).
- Golden look 0: stávající test C prošel beze změny čísel. Nové kontroly: rozpočty všech 18 looků ve všech LOD s/bez čepice; jedna plocha a vertex materiál; chodidla na zemi; výška ≤ 0,585 m bez čepice; přesná barva oblečení na hrudi; stabilita výšky a obrysu napříč LOD; sdílení šablon pro stejný look+barvu a odlišnost jiného looku; omezený počet šablon; přepnutí LOD bez stavby nových meshů; `look_for_seed` deterministický a rozložený přes katalog; čepice nahrazuje pokrývku; runtime `look` se dostane do modelu a zůstane mimo save data.

## Otevřené body a co čeká na schválení

1. **Výtvarné posouzení uživatele:** 18 vzhledů, jejich poměr, paleta, četnost doplňků a čitelnost ve skupině. Rozhoduje uživatel, ne agent.
2. **Produkční ukládání vzhledu:** implementovat `look` do `world_store` a `history_state`, testy uložení/načtení, migrace starých světů a chování při kopírování (dnes žádné není). `world_store.VERSION` podle návrhu není nutné zvyšovat.
3. **Staré světy:** zvolit, zda chybějící `look` odvodit z obsahu (návrh výše), nebo staré světy nechat jako samé C. Odvození mění vzhled existujících světů, proto je to rozhodnutí uživatele.
4. **A/B na Galaxy Tab A7:** tento milník tablet neměří; po schválení vzhledu změřit `gameplay` `regular`/`stress` proti `main` a ověřit cenu 18 looků a cache. Moto G73 zůstává otevřené jako u CA II.
5. **Vánoční čepice v autě:** známé omezení C (clearance −0,041 m) zůstává; nižší varianta pro auto není implementovaná. Non-Christmas vzhledy jsou pod stropem.
6. **Lavička a hřiště:** renderovány nejsou (volitelné); kotvy se nemění.
7. **LOD 2 obličej:** nemá oči ani ústa (zděděné z C), takže zblízka vypadá jako hladká hlava; ve vzdálenosti je to záměr. Pokud bude vadit, je to samostatné rozhodnutí o rozpočtu LOD 2.
8. **2D náhled:** je záměrně jednoduchý; detaily jako knírek a brýle jsou jen náznak. Případný plný redesign 2D není součástí.
