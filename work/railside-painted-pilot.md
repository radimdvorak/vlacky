# Malebné okolí železnice — pilot

**2026-11-22/23**, větev `experiment/railside-painted-pilot`, začleněná do `main`. Výchozí je schválená **B-lite** (`Railside.style = 3`) a **hrubší štěrk** (`SurfaceDetails.gravel_style = 1`); oprava opakování textury u lamp a spojů štěrkového lože i kolejnic v zatáčkách je součástí výchozího vzhledu. Simulace, ukládání a hratelnost jsou nedotčené, jde jen o kresbu krajiny. Regresní testy prošly (`Full` 3176, `view` 494).

## Souhrn

Železniční okraj (kamínky, trs trávy, občasné květy) generuje jeden společný generátor pro 2D mapu i 3D. Styly: **0** původní stav, **A** střídmá (první pilot, příliš nenápadná), **B** bohatší (příliš husté květy na jaře), **B-lite** (`style = 3`): tráva a kamínky jako B, květy řidší, bez shluků kolem zatáček a výhybek. Květy ve 3D jsou levné (20 trojúhelníků místo ≈ 64). B-lite je od schválení výchozí. Štěrk pod pražci má výchozí hrubší texturu (`gravel_style = 1`), opravené opakování u lamp a nově i plynulé spoje lože a kolejnic v zatáčkách (viz [Spoje štěrkového lože a kolejnic](#spoje-štěrkového-lože-a-kolejnic-v-zatáčkách)). Na Moto G73 se B-lite neukázala měřitelně levnější než B; rozhodl vzhled.

## Soubory

| Soubor | Role |
|---|---|
| `scripts/railside.gd` | styly (`STYLES`), barvy, `Railside.style` |
| `scripts/railside_blockers.gd` | společný index překážek: lože tratí, silnice, voda, jezera, stavby, výhybky, přejezdy, lesní a polní buňky, úseky mostů/ramp a tunelů |
| `scripts/railside_builder.gd` | generátor: `build_for(geometry, season)` v jednom kroku nebo `for_geometry()` + `run(budget_usec)` po částech |
| `scripts/landscape.gd` | 2D: kreslí seznam pod tratěmi, po úpravě ho staví po částech (2 ms na snímek) |
| `scripts/view3d/scenery.gd` | 3D: sdílené meshe `pebble`, `blossom` (20 tr.), `leaf` (4 tr.), stávající `tuft` |
| `scripts/view3d/surface_details.gd`, `world_view.gd`, `static_lamp_light.gd` | štěrk: `gravel_style`, oprava opakování textury, `bed_strip` se spoji |
| `scripts/view3d/road_surface.gd` | společné spoje silnic a štěrkového lože (`append`, `append_tapered`) |
| `tests/ballast_bed_checks.gd`, `tests/rail_strip_checks.gd`, `tests/view_test.gd` | geometrie lože a kolejnic, UV, opakování u lamp, kontrola skutečné sítě |
| `tools/railside_capture.gd`, `railside_cost.gd`, `gravel_capture.gd`, `ballast_scan.gd`, `railside_summary.py` | snímky, náklady na PC, štěrk, sken tratí, souhrn měření na telefonu |
| `experiments/view3d/comparison.gd`, `tablet_entry.gd`, `tools/experiment-3d-android.ps1` | profily `railside_cost` a `railside_zoom` pro Android (po začlenění stylu B-lite odstraněny z menu; historické) |

## Co B-lite mění proti B

| | B | **B-lite** |
|---|---|---|
| krok po trati | 15 | 15 |
| kamínky | 80 % míst, velikost 1,3–3,0, 8 % velkých kamenů | 68 % míst, velikost 1,1–2,3, **žádné velké kameny** |
| trsy | 3 lístky, 70 %, dvojice 25 % | stejně, ve 3D **2 lístky** na trs |
| květy | 20 %, shluky po 3 | **12 %**, shluky nejvýš po 2, odstup ≥ 40 jednotek po trati, **žádné v zatáčkách** (poloměr < ≈ 120) |
| jaro | květů ×1,6 | ×1,25 |
| zima | bělavé kamínky | střední šedé kamínky, mírný kontrast proti sněhu |
| podzim | opadané listí | stejné, ale s odstupem (žádné pásy) |
| květ ve 3D | koule ≈ 64 tr. | plochá hvězdice 20 tr., list 4 tr. |

Žádný styl nezasahuje do prostoru kolejí, výhybek (60 jednotek) a přejezdů (55 jednotek). U mostů a ramp se vynechá celá rampa (`polovina mostu + 260`), u tunelu úsek ± 40; ve 3D se navíc zahodí vše, co leží u zvednuté koleje (`rail_height > 0,03`).

## Konzistence 2D a 3D

- Obě strany volají **`RailsideBuilder.build_for(geometry, season)`** nad stejnou geometrií světa (`WorldState.read_geometry()`), tedy ze stejných křivek (baked body tratě) a se stejným indexem překážek. Test ověřuje, že 2D mapa kreslí přesně tolik ozdob, kolik vrací generátor.
- Rozmístění nezávisí na pořadí tratí (stopy se řadí podle polohy; test) ani na zbytku světa.
- **Zbylé rozdíly:** ve 3D se kvůli zvednuté koleji (`rail_height`) vynechají ozdoby, které 2D kreslí; 3D vynechává ozdoby mimo podložní desku. Zbytek je shodný.

## Výkon 2D seznamu po úpravě

Velký svět (4 tratě, 7 077 jednotek): generování celého seznamu 21 ms (B-lite 19 ms, B 23 ms), z toho čtení geometrie 3,3 ms a indexování překážek 3,2 ms. Původně se celý seznam stavěl v jednom snímku (≈ 38 ms). Teď snímek po úpravě zaplatí jen čtení a index (+7 ms nad běžným překreslením), zbytek běží po 2 ms na snímek (10–12 snímků, ≈ 0,3 s); starý seznam zůstává na obrazovce, dokud nový není hotový. Test: nová trať dostane okraj, `Zpět` ho odstraní.

## Stavění, mazání a Zpět (2D seznam)

Přestavba seznamu po úpravě trati běží po 2 ms řezech. Test v `tests/painted_view_checks.gd` ověřuje:

- nová trať dostane ozdoby a seznam se staví po částech,
- staré ozdoby zůstávají na mapě, dokud nový seznam není hotový,
- `Zpět` během rozpracované přestavby zahodí částečný seznam; výsledek neobsahuje ozdoby odstraněné trati.

Spuštěno na PC: `view` 435 kontrol, `Full` 3104, `Play` 1745 a `Railway` 251, vše bez selhání.

## Výsledky na PC (`tools/railside_cost.gd`, velký svět, blízký pohled, teplé sestavení)

| | 0 | B | **B-lite** |
|---|---|---|---|
| ozdob | 0 | 1 019 | **887** |
| kamínky / trsy / květy | 0 | 594 / 339 / 86 | 509 / 330 / 48 |
| trojúhelníky (primitives) | 342 384 | 354 477 (+3,5 %) | **349 283 (+2,0 %)** |
| draw calls | 221 | 228 | 229 |
| sestavení 3D světa | 618 ms | 638 ms | 636 ms (+3 %) |
| 2D seznam, celé generování | 3 ms | 23 ms | 19 ms |

Dřívější odhad „B +13 % trojúhelníků“ platil pro jiné kamery a kulové květy; porovnatelné jsou jen hodnoty z tabulky.

## Moto G73: A/B 0 / B / B-lite

Zařízení: `moto g73 5G`, Motorola, Android 14, GPU PowerVR B-Series BXM-8-256, ADB přes Tailscale (nabíječka připojená, displej probuzený). Benchmark `cz.vlacky.hra.benchmark` na izolované kopii světa (`large-3d.world.json`), běžná hra `cz.vlacky.hra` a její data nedotčené, vždy `-Device` a `-KeepInstalled`.

Měřeno na fixture `stress`, pevné rozlišení (blízký a zoom 2 000 × 900; kabina a široký 2 400 × 1 080), dynamická pojistka vypnutá. Každá varianta má **šest měření**: tři běhy, v každém dvě opačně řazená kola. Časy jsou diagnostika skutečného provozu při vysokém pevném rozlišení, **nikoli běžné herní FPS**.

| Pohled | Styl | Průměr / P95 (ms) | P99 | max (průměr) | Draw calls | Trojúhelníky |
|---|---|---:|---:|---:|---:|---:|
| blízký | 0 | 34,32 / 56,0 | 66,4 | 71 | 392 | 814 626 |
| blízký | B | 35,22 / 55,3 | 67,1 | 72 | 404 | 836 768 |
| blízký | B-lite | 35,94 / 62,9 | 74,4 | 83 | 404 | 830 894 |
| kabina | 0 | 36,71 / 58,0 | 69,8 | 85 | 302 | 637 888 |
| kabina | B | 37,12 / 59,4 | 71,6 | 84 | 310 | 649 365 |
| kabina | B-lite | 37,44 / 60,2 | 74,2 | 87 | 309 | 646 707 |
| široký | 0 | 48,90 / 82,0 | 88,1 | 95 | 422 | 866 131 |
| široký | B | 49,07 / 81,0 | 89,1 | 94 | 422 | 866 131 |
| široký | B-lite | 49,25 / 82,7 | 92,2 | 95 | 422 | 866 131 |
| zoom pomalý | 0 | 42,81 / 67,9 | 80,7 | 92 | 397 | 765 056 |
| zoom pomalý | B | 44,17 / 71,8 | 80,8 | 91 | 413 | 790 293 |
| zoom pomalý | B-lite | 44,13 / 72,4 | 81,9 | 98 | 413 | 783 400 |
| zoom rychlý | 0 | 42,86 / 69,5 | 78,7 | 87 | 398 | 765 916 |
| zoom rychlý | B | 43,25 / 68,8 | 78,7 | 89 | 414 | 789 591 |
| zoom rychlý | B-lite | 43,93 / 71,1 | 80,8 | 89 | 415 | 784 343 |

- **B-lite není měřitelně levnější než B.** V blízkém pohledu je o ≈ 0,7 ms pomalejší než B a o ≈ 1,6 ms než stav 0; v kabině o ≈ 0,3 ms než B; v pomalém zoomu je rozdíl ≈ 0. Rozptyl mezi jednotlivými koly je až ±1,5 ms, takže rozdíly jsou v šumu. P95 v blízkém pohledu vyšlo u B-lite hůř (62,9 vs 55,3 ms).
- **Široký nadhled je u všech stylů stejný** (stejné draw calls i trojúhelníky): drobnosti se v dálce skryjí. Průměr ≈ 49 ms je daný vysokým pevným rozlišením, ne ozdobami.
- **Dlouhé snímky** (> 33,3 ms) jsou v této diagnostice běžné: blízký 153–207 z ≈ 342 snímků, kabina 191–210 z ≈ 324, široký 189–208 z ≈ 245 (z toho 191 > 40 ms a 102 > 50 ms), zoom 489–567 z ≈ 690. Je to důsledek vypnuté pojistky a vysokého pevného rozlišení, ne běžné hraní.
- **Přestavba 3D světa:** styl 0 ≈ 626–632 ms, B ≈ 709–734 ms, B-lite ≈ 700–710 ms.

P99, max a počty dlouhých snímků jsou průměry přes jednotlivá měření; tabulka neuvádí nejhorší snímek ze všech běhů. Naměřená maxima jednotlivých kol sahají k 104 ms, shodně i bez ozdob.

### Proč `railside_zoom` dřív selhával

Nebyl to pád hry ani chyba GDScriptu. Full logcat ukázal, že aplikace běžela dál a po skončení profilu se vrátila do menu. Skript měl výchozí timeout 300 s, ale profil potřebuje přibližně 8–9 minut (12 případů × 30 s + příprava), takže po dvou případech vzdal, zatímco aplikace pokračovala.

Oprava v `tools/experiment-3d-android.ps1`: timeout podle profilu (`railside_zoom` 900 s, `railside_cost` 600 s, dlouhé hitch/forest profily 600–900 s), při selhání se ukládá celý logcat, `dumpsys activity` a `dumpsys power`, detekce ukončení aplikace a hláška s počtem zachycených případů; po neúspěšném běhu se benchmark zastaví, aby se nemíchal s dalším během. Ověřeno: `railside_zoom` dokončil všech 12 případů, `railside_cost` všech 18 (přidán široký nadhled) a `tools/railside_summary.py` nově vypisuje i počty snímků nad 33,3 / 40 / 50 ms.

### Moto G73 po opravě spojů (smoke)

Jeden běh `railside_zoom` s hotovým APK (12 případů, dvě kola), pevné rozlišení 2 000 × 900, pojistka vypnutá, `-Device` a `-KeepInstalled`; běžná hra ani její data se neměnily, benchmark zůstal nainstalovaný. Všech 12 případů doběhlo bez chyby v logu.

| Pohled | Styl | Průměr / P95 (ms) | Draw calls | Trojúhelníky |
|---|---|---:|---:|---:|
| zoom pomalý | 0 | 43,04 / 65,6 | 398 | 765 849 |
| zoom pomalý | B | 43,63 / 69,6 | 413 | 789 044 |
| zoom pomalý | B-lite | 43,71 / 66,3 | 413 | 782 716 |
| zoom rychlý | 0 | 42,48 / 62,0 | 398 | 764 361 |
| zoom rychlý | B | 43,11 / 61,4 | 413 | 788 599 |
| zoom rychlý | B-lite | 43,56 / 64,9 | 414 | 782 439 |

Jde o **jeden smoke běh**, ne nové tříběhové A/B; čísla potvrzují, že se po opravě spojů nic nezhroutilo a B-lite zůstává v rozptylu předchozích měření. Spojová geometrie přidává na celém světě méně než 8 000 trojúhelníků, takže se v těchto rozdílech nedá izolovat. Kolejnicová část spoje přišla až po tomto běhu a na telefonu se znovu neměřila.

## Screenshoty a srovnání (PC, uživatelův velký svět, sloupce 0 | B | B-lite)

- [blite-3d-overview.jpg](railside-painted-pilot/blite-3d-overview.jpg), [blite-3d-near.jpg](railside-painted-pilot/blite-3d-near.jpg), [blite-3d-cab.jpg](railside-painted-pilot/blite-3d-cab.jpg): 3D nadhled, blízký pohled, kabina.
- [blite-3d-bridge-bend-switch.jpg](railside-painted-pilot/blite-3d-bridge-bend-switch.jpg): rampa mostu, nejostřejší zatáčka, výhybka.
- [blite-2d-summer.jpg](railside-painted-pilot/blite-2d-summer.jpg), [blite-2d-bridge-bend-switch.jpg](railside-painted-pilot/blite-2d-bridge-bend-switch.jpg): 2D mapa, oddálená a přiblížená, most, zatáčka, výhybka.
- [blite-spring-3d.jpg](railside-painted-pilot/blite-spring-3d.jpg), [blite-spring-2d.jpg](railside-painted-pilot/blite-spring-2d.jpg): jaro u zatáček a výhybek.
- [blite-autumn-winter.jpg](railside-painted-pilot/blite-autumn-winter.jpg), [blite-autumn-winter-2d.jpg](railside-painted-pilot/blite-autumn-winter-2d.jpg): podzim a zima.
- Starší srovnání 0 | A | B: [3d-near.jpg](railside-painted-pilot/3d-near.jpg), [2d-summer.jpg](railside-painted-pilot/2d-summer.jpg), [seasons-3d.jpg](railside-painted-pilot/seasons-3d.jpg), [seasons-2d.jpg](railside-painted-pilot/seasons-2d.jpg).

Vizuální hodnocení (mé, statické snímky z PC):
- B-lite si drží to, co B přidával: pestrá tráva a kamínky u lože a drobné květy; ztrácí jen hustotu květin a shluky. Na jaře nevzniká souvislý květinový lem u zatáček a výhybek (výhybka a přejezd zůstávají čisté), podzimní listí netvoří pásy.
- U ramp mostů nic neleží ve vzduchu ani pod konstrukcí (rampa je prázdná).
- **Slabší místo:** z nadhledu se rozdíl proti stavu 0 skoro ztrácí (stejně jako u B); největší přínos je zblízka a v kabině. Při zoomu jsem nic nesledoval v pohybu.
- Čitelnost kolejí a výhybek se nezhoršila; ve 2D při oddálení kamínky zmizí a zůstanou jen trsy a květy.

## Štěrk pod pražci

Nápad: nepravidelná textura, která vypadá jako štěrk (inspirace: fotografie kolejiště se štěrkem; stránku jsem nemohl přečíst, licenci jsem neviděl, nic z ní se nepřebírá).

**Nalezená chyba:** textura štěrku lože (`ballast.svg`, ve 3D od `SurfaceDetails.apply(..., "gravel")`) se v hrách se světly vůbec nekreslila: `static_lamp_light.gd` vytváří kopie materiálů s `texture_repeat = false` a souřadnice textury lože jdou daleko mimo 0–1 (−58 až +39), takže se použil jediný okrajový bod a lože bylo hladké. Oprava: materiál lože nese značku `tiled` a kopie z lamp si opakování ponechá. Po opravě je vidět i současná jemná textura (zrnitý písek). Oprava je schválená a výchozí; mění vzhled lože ve světech s lampami.

**Návrh hrubší textury** (`gravel_style = 1`, `assets/textures/ballast-coarse.svg`): 256 × 256, tileovatelná, nepravidelné 5–7hranné kameny v několika šedých odstínech, světlé odlesky, tmavé mezery a měkké skvrny proti opakování; dlaždice ≈ 0,55 jednotky místo 0,33. Šedá, takže násobí barvu lože a drží sezónní paletu.

**Ověření opravy:** materiál lože má `repeat = true` i po kopii pro lampy, a to ve všech třech obdobích a obou stylech. Snímky u lampy potvrzují, že se textura kreslí i se svícením.

**Nové snímky** (PC, 1 280 × 720; vlevo `gravel_style 0`, vpravo `1`; zdrojové PNG jsou v `C:\Users\drad\AppData\Local\Temp\opencode\gravel-capture\`):

- Léto: [zblízka](railside-painted-pilot/gravel-compare-summer-close.jpg), [blízký nadhled](railside-painted-pilot/gravel-compare-summer-near.jpg), [široký](railside-painted-pilot/gravel-compare-summer-high.jpg), [nízký pohled](railside-painted-pilot/gravel-compare-summer-low.jpg), [zatáčka](railside-painted-pilot/gravel-compare-summer-bend.jpg), [zatáčka zblízka](railside-painted-pilot/gravel-compare-summer-bend_close.jpg), [výhybka](railside-painted-pilot/gravel-compare-summer-switch.jpg), [výhybka zblízka](railside-painted-pilot/gravel-compare-summer-switch_close.jpg), [u lampy](railside-painted-pilot/gravel-compare-summer-lamp.jpg).
- Podzim: [zblízka](railside-painted-pilot/gravel-compare-autumn-close.jpg), [blízký nadhled](railside-painted-pilot/gravel-compare-autumn-near.jpg), [široký](railside-painted-pilot/gravel-compare-autumn-high.jpg), [nízký pohled](railside-painted-pilot/gravel-compare-autumn-low.jpg), [zatáčka](railside-painted-pilot/gravel-compare-autumn-bend.jpg), [zatáčka zblízka](railside-painted-pilot/gravel-compare-autumn-bend_close.jpg), [výhybka](railside-painted-pilot/gravel-compare-autumn-switch.jpg), [výhybka zblízka](railside-painted-pilot/gravel-compare-autumn-switch_close.jpg), [u lampy](railside-painted-pilot/gravel-compare-autumn-lamp.jpg).
- Zima: [zblízka](railside-painted-pilot/gravel-compare-winter-close.jpg), [blízký nadhled](railside-painted-pilot/gravel-compare-winter-near.jpg), [široký](railside-painted-pilot/gravel-compare-winter-high.jpg), [nízký pohled](railside-painted-pilot/gravel-compare-winter-low.jpg), [zatáčka](railside-painted-pilot/gravel-compare-winter-bend.jpg), [zatáčka zblízka](railside-painted-pilot/gravel-compare-winter-bend_close.jpg), [výhybka](railside-painted-pilot/gravel-compare-winter-switch.jpg), [výhybka zblízka](railside-painted-pilot/gravel-compare-winter-switch_close.jpg), [u lampy](railside-painted-pilot/gravel-compare-winter-lamp.jpg).
- Starší srovnání: [gravel-3d.jpg](railside-painted-pilot/gravel-3d.jpg), [gravel-3d-crop.jpg](railside-painted-pilot/gravel-3d-crop.jpg).

Hodnocení: styl 1 je zblízka zřetelně pestřejší a víc připomíná štěrk; z nadhledu splývá do jemné zrnitosti (to je žádoucí). Cena: jedna textura 256 × 256 s mipmapami, bez dalších objektů; na telefonu neměřeno. Aliasování a blikání v pohybu zatím nejsou posouzené. Ve 2D se nic nemění.

## Spoje štěrkového lože a kolejnic v zatáčkách

**Příčina:** lože i kolejnice se stavěly pomocí `WorldView._strip()` jako samostatné obdélníky mezi vzorky trati. Na vnější straně zatáčky mezi sousedními obdélníky zůstal klín, kterým prosvítala zelená louka u lože a štěrk mezi kolejnicemi. U lože to byly pravidelné zelené zářezy, u kolejnic přerušená tmavá čára.

**Oprava:** lože používá stejný princip jako silnice: `RoadSurface.append()` přidá k obdélníkům kulaté spoje na vnější straně každého zatáčení. Nová statická funkce `WorldView.bed_strip()` nahrazuje `_strip()` jen pro lože. Šířka 19 jednotek (polovina), výška 0,02 a výškový profil mostů a ramp se nemění. UV štěrku se dál počítají ze světové polohy, takže textura zůstává spojitá a opakuje se stejně jako dřív. Lože zůstává jedna síť, takže draw calls nerostou.

**Kolejnice:** stejnou vadu měly i kolejnice, protože každý úsek se posouval o 9 jednotek do strany vlastním směrem. Nově `WorldView.rail_points()` posune vzorky trati do středu kolejnice s mitrem, takže směr se mezi úseky plynule mění, a `WorldView.rail_strip()` na výslednou čáru použije stejné spoje jako lože. Rozchod 9 jednotek, šířka 1,7 jednotky a výšky z profilu zůstávají; jiné objekty, které `_strip()` používají (břehy, mostní prvky), se nemění.

**Geometrické kontroly** (`tests/ballast_bed_checks.gd`):
- vnější roh je pokrytý pro levé i pravé zatáčky 20–180°; testy procházejí body na vnějším oblouku, nejen počítají trojúhelníky,
- S-křivka a uzavřená smyčka včetně spoje prvního a posledního úseku,
- opakované body a krátké úseky nedělají degenerované trojúhelníky,
- rampa a most mají na spoji stejnou výšku jako sousední díly,
- UV jsou spojité a pro `gravel_style` 0 i 1 je odpovídá světové poloze,
- kopie materiálu pro lampy si ponechá `texture_repeat` u lože a vypne ho u netexturovaných materiálů.

`tests/view_test.gd` navíc ověřuje, že skutečná síť postaveného světa obsahuje spojové trojúhelníky (stará geometrie jich měla jen dva na úsek). `tests/rail_strip_checks.gd` kontroluje kolejnice: rozchod a šířku na rovince, oba okraje kolejnice v levých i pravých zatáčkách 20–90°, S-křivku, uzavřenou smyčku, rampu a opakované body. Při dočasném vrácení na starou geometrii testy selhaly u lože na 120°, 179°, 180°, S-křivce, smyčce a opakovaných bodech, u kolejnic na 20°, 45°, 90°, S-křivce i smyčce; s opravou procházejí.

**Snímky před/po** (vlevo před, vpravo po; nahoře `gravel_style 0`, dole `1`):

- Léto: [levá zatáčka](railside-painted-pilot/ballast-join-summer-left.jpg), [pravá zatáčka](railside-painted-pilot/ballast-join-summer-right.jpg), [S-oblouk](railside-painted-pilot/ballast-join-summer-s.jpg), [výhybka](railside-painted-pilot/ballast-join-summer-switch.jpg), [rampa](railside-painted-pilot/ballast-join-summer-ramp.jpg), [most](railside-painted-pilot/ballast-join-summer-bridge.jpg), [smyčka](railside-painted-pilot/ballast-join-summer-loop.jpg).
- Další období a lampy: [zima, levá zatáčka](railside-painted-pilot/ballast-join-winter-left.jpg), [zima, výhybka](railside-painted-pilot/ballast-join-winter-switch.jpg), [zima, rampa](railside-painted-pilot/ballast-join-winter-ramp.jpg), [podzim, S-oblouk](railside-painted-pilot/ballast-join-autumn-s.jpg), [léto u lampy](railside-painted-pilot/ballast-join-summer-lamp.jpg), [zima u lampy](railside-painted-pilot/ballast-join-winter-lamp.jpg).
- Detaily kolejnic (lože je v obou stejné, mění se jen kolejnice; dvojnásobné zvětšení, vlevo před, vpravo po): [levá zatáčka](railside-painted-pilot/rail-join-left.jpg), [pravá zatáčka](railside-painted-pilot/rail-join-right.jpg), [výhybka](railside-painted-pilot/rail-join-switch.jpg).

Pozorování: zelené zářezy na vnějších rozích zmizely u obou textur ve všech obdobích; obrys lože je plynulý a přebytečná geometrie se schová pod pražce. Na rampě a mostě zůstala výška i sklon. Při pohledu zblízka, z blízka i z výšky se textura chová stejně jako před opravou, bez nových švů; opakování hrubší textury je vidět jen z velmi blízka, stejně jako u předchozího stylu. Kolejnice v zatáčkách navazují plynule, bez přerušované tmavé čáry.

**Cena na PC** (`tools/railside_cost.gd`, velký svět):

| Styl | Draw calls | Trojúhelníky před → po | Sestavení světa před → po |
|---|---:|---:|---:|
| 0 | 221 → 221 | 342 384 → 350 161 (+7 777) | 607–619 → 648–715 ms |
| B | 228 → 228 | 354 477 → 362 254 (+7 777) | 648–663 → 700–721 ms |
| B-lite | 229 → 229 | 349 285 → 357 062 (+7 777) | 637–647 → 660–762 ms |

Z toho připadá ≈ 707 trojúhelníků na lože a ≈ 7 070 na spoje kolejnic; draw calls zůstaly stejné. Měření sestavení probíhala v různých časech a na vytíženějším PC kolísala i bez změny kódu (naměřeno 648–1 346 ms), takže rozdíl nelze připsat jen geometrii. Frametime s vypnutým vsync se pohyboval kolem 2–3 ms před i po; rozdíl je pod šumem měření.

## Rizika

- B/B-lite přidávají 2–3 % trojúhelníků; na Moto G73 bez měřitelného rozdílu, na Galaxy Tab A7 neměřeno.
- Rozdíly 2D/3D (zvednutá kolej, podložní deska), viz výše.
- Kolejnice mají mitr klampovaný pro vlasové obraty; běžné oblouky hry jsou hluboko pod limitem. Spojení kolejnic je ověřené testy a snímky, ale samostatně neměřené na telefonu.
- Spojové klíny se na vnitřní straně překrývají se sousedními obdélníky; barva i UV jsou stejné, takže překryv není vidět. Chování při pohybu a zoomu je ověřené jen statickými snímky.
- Aliasování a blikání hrubšího štěrku v pohybu nejsou posouzené na telefonu; na PC se při statických pohledech neprojevily.
- Na Galaxy Tab A7 neproběhlo měření ani vizuální kontrola; tablet nebyl k dispozici.

## Jak měření zopakovat

Měření na Moto G73 je hotové; níže je postup pro další zařízení nebo opakování. Čísla se neodhadují, tabulky se plní z výstupu skriptů.

> Historická reprodukce: profily `railside_cost` a `railside_zoom` byly po začlenění stylu B-lite odstraněny z menu benchmarku. Příkazy níže by dnes skript odmítl; fungují jen proti staršímu sestavení, které je ještě obsahovalo.

**Příprava:** `adb devices -l` musí ukázat jediné zařízení (u Tailscale `adb connect <ip>:<port>`; port se mění; telefon odemčený, probuzený, na nabíječce). Vždy `-Device <serial>` a `-KeepInstalled`, nic neodinstalovávat. Svět: kopie `%LOCALAPPDATA%\Vlacky\benchmarks\large-3d.world.json`.

```powershell
$env:GODOT_CONSOLE = '<cesta ke Godot 4.7.2 console>'
$device = '<serial>'
$world = Join-Path $env:LOCALAPPDATA 'Vlacky\benchmarks\large-3d.world.json'
adb -s $device shell input keyevent KEYCODE_WAKEUP
# první běh sestaví a nainstaluje APK, další použijí -Apk <cesta> -ReuseInstalled
.\tools\experiment-3d-android.ps1 -Device $device -KeepInstalled -Fixture stress -WorldFile $world -Profile railside_cost
python tools\railside_summary.py <results.json> <railside_cost.log>
```

**Scénáře:**
- `railside_cost`: varianty `s0` (současný stav), `sB`, `sBL` (B-lite) × pohledy `near` (ostře na třetinu nejdelší tratě, vzdálenost 5,5), `wide` (široký nadhled) a `cab` (kabina vlaku), 12 s měření, pevné rozlišení, pojistka vypnutá; každá kombinace dvakrát (druhé kolo v opačném pořadí). Výstup: průměr, P95, P99, max, draw calls, trojúhelníky, počet ozdob (`RAILSIDE_CASE`), čas přestavby světa a počty snímků nad 33,3 / 40 / 50 ms.
- `railside_zoom`: pomalý a rychlý zoom (trojúhelníková vlna 3,5–16 jednotek kolem téže tratě, 30 s), stejné varianty.

**Opakování:** alespoň 3 běhy `railside_cost` na ochlazeném telefonu (pauza mezi běhy, stejná teplota); průměry a rozptyl kol uvádět zvlášť. Porovnat B-lite s B a s 0: průměr, P95/P99, trojúhelníky a draw calls, čas přestavby světa; rozdíly pod ≈ 1 ms považovat za šum. Timeout řeší profil sám (`railside_zoom` 900 s, `railside_cost` 600 s); ručně zadaný `-TimeoutSeconds` má přednost.

**Výchozí hodnoty:** `Railside.style = 3` a `SurfaceDetails.gravel_style = 1`; měřicí nástroje si styly pro A/B nastavují samy.

**Co se nesmí:** měnit číslo verze, vytvářet tag ani vydávat bez výslovného pokynu.

## Doporučení

- **B-lite:** od schválení výchozí (`style = 3`). Výkonnostní zisk proti B se na telefonu nepotvrdil, ale vzhled byl schválen; B a A zůstávají jen pro srovnání.
- **Hrubší štěrk:** od schválení výchozí (`gravel_style = 1`).
- **Oprava opakování textury u lamp:** přijata, ověřená ve všech obdobích a stylech.
- **Spoje štěrkového lože a kolejnic:** opravené a pokryté geometrickými testy; viz [Spoje štěrkového lože a kolejnic](#spoje-štěrkového-lože-a-kolejnic-v-zatáčkách).
- **Další ověření:** Galaxy Tab A7 (běžné hraní, zoom, večer), pohyb a blikání hrubšího štěrku, delší hraní. Případné další detaily kolejnic řešit samostatně, pokud je dítě nebo uživatel uvidí.
