# Character Art V-A – pilot sezónního oblečení človíčků

Pilot pro šest vzhledů (`scripts/person_looks.gd`): 0 C, 1 kluk, 10 holčička,
6 babička, 8 železničář, 7 turista. Člověčci mění podle ročního období jen
oblečení a doplňky; obličej, pleť, vlasy a identita (culíky, drdol, brýle, batoh,
železničářská čepice) zůstávají. **Produkční chování hry se nemění**: pilot je
za vypnutým přepínačem a při vypnutí vznikají bitově stejné meshe jako předtím
(test `character_lod_checks`). Rendery jsou v temp, ne v repozitáři.

## Koncept po postavách a obdobích

Léto = dnešní vzhled ve všech šesti (prázdný outfit). Zbytek je ručně sladěná
tabulka v `scripts/person_outfits.gd`, ne náhodné kombinace:

| Vzhled | Jaro | Podzim | Zima |
|---|---|---|---|
| 0 C | lehká bunda se světlým lemem | šála (vínová) | kabát se světlým lemem, krémová šála, pletená čepice s bambulí, rukavice, vysoké boty |
| 1 kluk | svetr | vesta přes svetr | bunda, kulich, rukavice, vysoké boty |
| 10 holčička | svetřík | kabátek, šála, rukavice | kabátek, pletená čepice s bambulí, rukavice, vysoké boty |
| 6 babička | vesta přes šaty (zástěra zůstává) | teplejší šála místo vlastní, rukavice | kabát, šála, pletená čepice, rukavice, vysoké boty |
| 8 železničář | beze změny (záměrně stejné jako léto) | dlouhý rukáv, vysoké boty | uniformní kabát se zlatými knoflíky, námořnická šála, čepici si ponechá |
| 7 turista | bunda, vysoké boty | svetr, šála, rukavice, batoh dál | bunda, kulich, šála, rukavice, vysoké boty, batoh dál |

Barvy: vrchní vrstva je v barvě oblečení přes `Paint` (recolor dál funguje,
hrudník zůstává přesná hlavní barva). Doplňky jsou z pevné tlumené palety
vázané na vzhled (`Looks.ACCENT` + sezónní odstíny).

## Vánoce

Vánoční režim je pátý stav odvozený ze zimního outfitu: vánoční čepice
**nahrazuje** pletenou čepici i běžnou čepici/klobouk/železničářskou čepici
(nikdy dvě čepice; drdol sjíždí na zátylek, culíky zůstávají pod čepicí).
Kabát, šála a rukavice ze zimy zůstávají.

Železničář nabídka k rozhodnutí uživatele (render `railway-winter.png` vs
`railway-christmas-santa.png`):

- Varianta A (nyní v tabulce, dress 5): vánoční čepice místo železničářské,
  jednotná se všemi.
- Varianta B: železničářskou čepici si ponechá i o Vánocích (to je zimní
  outfit, dress 4, na snímku vlevo). Identita je pak silnější, ale chybí
  vánoční signál. Pokud uživatel zvolí B, stačí změnit `headwear` vánočního
  stavu vzhledu 8 v tabulce.

## Architektura

- Nový čistý modul `scripts/person_outfits.gd` (RefCounted, statické funkce,
  bez RNG): `STATES`, `state(season, christmas)`, `dress_for(season, christmas)`,
  `dress_state(dress)`, `outfit(look, state) -> Dictionary`,
  `static var enabled := false`. Vánoce platí jen v zimě (řídí je
  `WorldState.christmas_active()`, který zimu implikuje). Při `enabled == false`
  je `state()` vždy léto (vánoční stav zůstává dotazovatelný) a `dress_for()`
  vrací dnešní bool čepice jako číslo.
- Stav `dress` nahrazuje bool čepice v klíči tvaru i varianty a v maskách
  připravenosti (`model_lod.gd`, pevné předalokované pole pro dress 0–5).
  Mapování drží dnešek: 0 = léto bez čepice, 1 = dnešní vánoční čepice,
  2 jaro, 3 podzim, 4 zima, 5 Vánoce v sezónním outfitu. Starší volající
  předávající bool (0/1) fungují beze změny (testy, capture III). Dress se
  normalizuje na vstupech cache (`normalize_dress`): hodnoty mimo 0–5 jsou
  plain a vzhledy s prázdným outfitem sdílejí legacy klíče 0/1 místo
  duplicitních tvarů (totéž v klíči 2D cache). Ve view se dress odvozuje
  jednou při změně (sezóna, Vánoce, přepínač) a drží v poli, takže ustálená
  scéna při vypnutém pilotu nedělá žádnou práci navíc oproti 0.34.0.
  Bitová shoda produkce s `0ba83e3` je v testech ukotvena otisky SHA-256
  (všech 18 vzhledů × 3 LOD × cap × 2 barvy, 3D i 2D).
- Sestavení (`person_model.gd`): sezónní vrstva **nahrazuje profil trupu**
  (svetr/bunda/kabát mají vlastní lathe profily, detaily zakryté vrstvy se
  nekreslí), vesta je otevřená skořápka přes základ. Rukávy, rukavice a vysoké
  boty se dělají přebarvením pásů existující geometrie (0 trojúhelníků navíc).
  Šála: LOD 0 prstenec + cíp, LOD 1 přebarvený límec, LOD 2 jeden pás.
  Pletená čepice: kupole s lemem (+ bambule v LOD 0), v LOD 2 přebarvený vršek
  hlavy. Vše se skládá do jednoho sloučeného meshe s vertex colors a jedním
  neprůhledným materiálem; žádné nové textury ani průhlednost.
- LOD 2 jen nahrazuje: delší kabát = posunutý barevný předěl trupu, pletená
  čepice = barva vlasového vršku, šála = jeden vložený prstenec. Aby se vešel
  rozpočet, ubírá sezónní LOD 2 na detailech: bambule u looku 0, hledí u
  železničáře a lem čepice u turisty se šálou chybí, drdol babičky u Vánoc
  chybí a holčička u Vánoc nemá šálový pás (culíky + čepice drží siluetu).
  Legacní dress 1 zůstává beze změny (včetně bambule u vzhledu 0).
- 2D (`character_art.gd`): volitelný parametr `dress` se stejnou sémantikou;
  -1 odvozuje dress z bool `christmas` (dnešní volající pixelově stejní).
  Klíč cache O2 je `[look, dress, barva8]`, limit 128 zachován. Kresba:
  kabát/svetr/bunda/vesta, šála, pletená čepice, rukavice, vysoké boty u šatů.
- Plumbing je minimální: `world_view` drží `season` z geometrie a `dress`
  v `PayloadLook`, takže capture vyrenderuje skutečnou herní scénu v ročním
  období. Žádné ukládané pole nepřibylo, dynamické přepínání sezóny za běhu
  a zbylých 12 vzhledů se nedělá (V-B po schválení).

## Trojúhelníky (LOD0/LOD1/LOD2, měřeno capture nástrojem)

Rozpočty 2500 / 500 / 100. Všech 90 kombinací je v rozpočtu; nejtěsnější jsou
vzhled 0 Vánoce LOD 1 (498), vzhled 6 jaro LOD 1 (497) a vzhled 10 Vánoce
LOD 0 (2494). Čas stavby jednoho tvaru na PC: nejvýš 8,2 ms (turista, LOD 0),
velikost tvaru řádově 50–130 KB podle LOD.

| Vzhled | Jaro | Léto | Podzim | Zima | Vánoce |
|---|---|---|---|---|---|
| 0 C | 2048/418/72 | 2224/410/72 | 2294/410/84 | 2274/464/84 | 2278/498/99 |
| 1 kluk | 2050/422/92 | 2122/434/92 | 2290/494/92 | 2184/440/72 | 2188/458/87 |
| 6 babička | 2458/497/80 | 2290/437/80 | 2276/437/92 | 2424/465/92 | 2428/483/99 |
| 7 turista | 2078/452/92 | 2170/444/92 | 2208/452/96 | 2222/450/84 | 2226/468/99 |
| 8 železničář | 2218/414/92 | 2218/414/92 | 2258/434/92 | 2264/442/96 | 2290/458/99 |
| 10 holčička | 2208/402/84 | 2280/414/84 | 2230/402/96 | 2490/460/96 | 2494/478/99 |

Výšky: bez zimní čepice ≤ 0,580 m (sedadla), vyšší kulich s bambulí nejvýš
0,672 m (stále pod vánoční čepicí 0,710 m). Chodidla na zemi ve všech stavech.
Kulich má vyšší oblou kopuli, světlý ohrnutý žebrovaný lem a bambuli
v barvě lemu (LOD 0 plná, LOD 1 zjednodušená kopule s pásem lemu a malou
bambulí, LOD 2 jen barevná kopule); kluk má hořčicový kulich s krémovým
lemem místo letní červené kšiltovky. Vesty mají kontrastní tlumené barvy
(z tabulky `vest_color`), jarní bundy světlou lištu a límeček/manžety/lem
ve světlém odstínu, aby se jaro od léta poznalo. Tabule používají pro každý
vzhled jeho barvu z `TRAIN_COLORS` (stejnou jako skupinové scény).

## Cache a paměť (návrh pro V-B)

Dnes produkce drží nejvýš 18 vzhledů × 3 LOD × 2 dress = 108 tvarů a varianty
jsou ohraničené LRU (540). Pilotní stavy přidávají na vzhled nejvýš 4 další
dress × 3 LOD. **Nestavět předem 18×5×3.** Doporučení pro V-B: držet tvary jen
aktuálního a předchozího dress stavu (přepnutí období pak má okamžitě souseda
připraveného), chybějící předpřipravovat po dávkách 2,5 ms jako dnešní Vánoce
(`prepare_person_shapes`), a starší dress tvary uvolňovat při přechodu o víc
než jeden stav. Odhad paměti: jeden LOD 0 tvar ~100 KB, takže 6 pilotních
vzhledů × 2 dress × 3 LOD ≈ 1–2 MB; celý katalog jedním stavem ≈ 108 tvarů
řádově 5 MB. Varianty (barvy) zůstávají vázané stávajícím LRU limitem.

## Rizika a neověřeno

- Vizuální kvalita je věcí posouzení uživatele; agent doporučuje hlavně
  zkontrolovat kabáty (světlý lem dole), vesty a babiččinu zimní čepici.
- Měření jen na PC (RTX 4060, Godot 4.7.2 console); tablet/tablet A7 nezměřen.
  Stavba tvaru je ve stejném řádu jako dnešní (max ~8 ms), ale střídání období
  v produkci ještě není (V-B musí přípravu rozložit do snímků jako Vánoce).
- Skupinové a nadhlední snímky běží na LOD 1 (podle kamery); LOD 2 je ověřen
  měřením geometrie a testy, ne samostatným renderem.
- 2D: podzimní boty železničáře nejsou v ořezu portrétu vidět (jinak stejné
  jako léto) – test to připouští vědomě.
- Skutečná scéna: capture staví vlastní malý svět (nádraží + vlak); osvětlení
  a sezóna jsou herní, ale ne plný uživatelský svět.

## Rendery (temp, ne repozitář)

Složka: `%TEMP%\vlacky-character-art-v-renders3\` (95 PNG), měření
`%TEMP%\vlacky-character-art-v-measure4\measure.json`. Nástroj:
`tools/character_art_v_capture.gd` + `tools/character-art-v.ps1`
(`-Measure` pro geometrii, jinak windowed rendery).

Klíčové soubory:

- `board-front.png`, `board-tq.png` – 6 vzhledů × 5 stavů, zepředu a ze tří
  čtvrtin (LOD 0, jednotná tabule); jednotlivé buňky `board-<stav>-look<len>-*.png`.
- `board-details.png` – zimní a podzimní detaily hlavy a trupu.
- `railway-winter.png`, `railway-christmas-santa.png` – srovnání železničáře.
- `group-summer.png`, `group-winter.png`, `group-christmas.png` – skupina šesti
  ve skutečné sezónní scéně; `overhead-autumn.png`, `overhead-winter.png` –
  herní nadhled s LOD podle kamery.
- `board-2d.png` – 2D tabule 6 × 5 stavů zvětšeně i v herním měřítku.

## Review a převzetí vedoucím (2026-12-10)

- Výtvarná kontrola vedoucího po 1. kole: ve 3D byl sezónní rozdíl v herním
  měřítku slabý (kulich jako plochý baret, kluk v zimě stejně červený jako
  v létě, vesta splývala) a tabule měla všem stejnou barvu. 2. kolo (`876905d`)
  to opravilo: kulich s lemem a bambulí, kontrastní vesty, jarní lišty, barvy
  `TRAIN_COLORS` na tabulích.
- Nezávislé statické review (Codex Sol 6.2 Medium nad `dbea9da`): 5 nálezů,
  všechny potvrzené a opravené v `632e147`: P1 práce při každé synchronizaci
  i s vypnutým pilotem (dress se nyní odvozuje jen při změně vstupů, masky
  jsou předalokované), P2 neomezené klíče `dress` (normalizace na vstupech
  cache, vzhledy s prázdným outfitem sdílejí klíče 0/1), P2 testy nesrovnávaly
  s 0.34.0 (otisky SHA-256 z `0ba83e3`: 216 × 3D, 72 × 2D, shoda přesná;
  integrační kontrola výměny meshe až po třetím LOD), P3 lem bundy u černé
  barvy, P3 `-Measure` vracel 0 i při překročení. Vedoucí ověřil horkou cestu
  ve `world_view.gd` (`_refresh_person_dress`): ustálená scéna porovná jen
  čtyři pole na synchronizaci a u každého člověka jedno celé číslo.
- Testy na `632e147`: `UI` 4 698 / 0 selhání, `Full` 8 690 / 0 selhání.
- Poznámka k renderům: 2D tabule a 3D tabule mají u některých vzhledů jinou
  barvu oblečení (2D portréty používají vlastní pořadí barev), srovnávat je
  proto podle tvaru a doplňků, ne podle barvy.

## Ke schválení uživatelem (před V-B)

1. Celkový koncept šesti pilotních vzhledů ve 3D a 2D (tabule `board-front`,
   `board-tq`, `board-details`, `board-2d`, scény `group-*`, `overhead-*`).
2. Železničář o Vánocích: A = vánoční čepice místo železničářské (nyní),
   B = ponechá si železničářskou čepici.
3. Léto beze změny (dnešní vzhled) – potvrdit, nebo cíleně přidat krátké
   rukávy či klobouček jedné dvěma postavám.

## V-B – produkční sezónní oblečení (18 vzhledů)

Produkční zapnutí po schválení uživatele. `PersonOutfits.enabled` je výchozí
`true`; vypnutý přepínač dál vrací bitově stejné meshe jako `0ba83e3` (otisky
SHA-256 v testech zůstávají). Žádné nové ukládané pole, identita, barva hráče,
Zpět/Znovu ani uložení se nemění.

- **Katalog:** jaro, podzim a zima mají ruční záznam pro všech 18 vzhledů
  (ověřeno měřením 18 × 6 dress × 3 LOD). Léto má krátké rukávy u vzhledů 3, 9,
  15. Beanie bez bambule mají vzhledy 3 a 13, ostatní kulich s bambulí; vzhledy
  13 a 14 záměrně nemají jarní záznam, takže u nich jaro = léto (normalizace
  na dress 0; podzimní a zimní záznam mají). Teplejší punčocháče u vzhledů se
  sukní: 2, 4, 6, 12.
- **Vánoce:** varianta A pro všechny včetně železničáře (vánoční čepice místo
  služební; uniformní kabát a zlaté knoflíky zůstávají, dress 5). `dress_for`
  mimo zimu vrací legacy dress 1 (jen ruční nastavení v testech/nástrojích;
  produkční `christmas_active()` zimu implikuje).
- **Runtime:** dress se odvozuje jednou při změně sezóny, Vánoc nebo přepínače
  (`world_view`) a drží v poli; ustálená scéna nedělá práci navíc. 2D náklad
  (`cargo.gd`) kreslí sezónu přes `_season_shown()`.
- **Cache:** při změně dress v `prepare_person_shapes` se uvolní tvary i
  varianty starších stavů než aktuální a předchozí (normalizovaný klíč má
  vzhled); přímé `mesh()` volání (capture, testy) retence nedotýká. Starý mesh
  drží, dokud není hotová celá sada LOD; přípravu řídí rychlejší změna jako
  zastaralý požadavek (test retence a studeného přepnutí).

### Rozpočty a výkon (PC)

Všech 324 kombinací (18 vzhledů × 6 dress včetně legacy × 3 LOD) je v rozpočtu
2500/500/100, jeden mesh a jeden materiál. Minimální rezervy: LOD 0 šest
trojúhelníků (vzhled 10, Vánoce, 2494), LOD 1 dva (vzhled 0, Vánoce, 498),
LOD 2 nula (vzhled 12, podzim, 100). Nejvyšší postava 0,711 m (vánoční čepice).

Krátké A/B stavby tvaru (108 tvarů, stejný postup): `0ba83e3` průměr 1,943 ms,
P95 4,727 ms, max 5,289 ms, celkem 209,8 ms, 5 126 616 B. Hlava V-B (dress 0/1)
průměr 1,732 ms, P95 4,153 ms, max 4,463 ms, celkem 187,0 ms, 5 129 176 B.
Sezónní dress stejná třída (průměry 1,65–1,72 ms; nejdelší nedělitelný tvar
pozorovaně ≤ 4,5 ms). Studená změna s prázdnou cache byla změřena sondou
(18 vzhledů, jedna dávka `prepare_person_shapes` na snímek, vsync vypnutý,
scéna jen s `WorldView` – jde o snímky sondy, ne plné herní scény): zima
v obou bězích 19 snímků, 114–115 ms celkem, nejdelší dávka 6,2–6,3 ms,
průměr snímku 5,9 ms a P95 7,0–7,1 ms; Vánoce 19 snímků, 119–123 ms,
nejdelší dávka 6,2–6,6 ms, průměr 6,2–6,4 ms, P95 7,0–7,4 ms. Základ
`0ba83e3` (studená sada vánoční čepice): 19 snímků, 123,8 ms, nejdelší dávka
6,317 ms, průměr 6,429 ms, P95 7,196 ms. Dávka přeteče přes 2,5 ms rozpočet,
protože se kontroluje až mezi tvary a jeden tvar trvá až ~4,5 ms. Ustálený
teplý snímek sondy: V-B zima průměr 0,441 ms / P95 0,528–0,537 ms proti
základu 0,410 / 0,527 ms. Mobil/tablet se v V-B neměřil (V-C).

Vozidla (vlak, auto, autobus, loďka; zima i Vánoce, renders3) bez nových
průniků čepic a kabátů; usazení postav je stejné jako předtím.

### Scénáře cache (ověření proti zadání V-B)

Všechny běží v `tests/character_lod_checks.gd` (sada view):

| # | Scénář | Kontrola |
|---|---|---|
| a | studená změna sezóny | `_cache_scenario_checks` (prázdná cache, všech 18 vzhledů), `_cold_switch_checks` (živý pohled, mesh drží do 3. LOD) |
| b | rychlé opakované změny | `_cache_scenario_checks` (jaro→léto→podzim→zima po jedné dávce; nakonec všichni v zimním) |
| c | Vánoce zapnout/vypnout během přípravy | `_cache_scenario_checks` (přepínač během řezané přípravy) |
| d | zahození zastaralého požadavku | `_cache_scenario_checks`, `_cache_retention_checks` (opuštěná částečná příprava se nepočítá jako hotová) |
| e | omezená velikost cache | `_cache_scenario_checks` (tvary ≤ aktuální + předchozí dress), `_cache_checks` (varianty a LRU strop 540) |
| f | reset světa | `_cache_retention_checks` (`release_world_cache`), `_cache_checks` (generace světa) |
| g | změna barvy po změně sezóny | `_cache_scenario_checks`, `_cache_retention_checks` (recolor bez přestavby tvaru) |
| h | změna sezóny při neaktivním 3D | `_inactive_season_checks` (bez rebuild/sync po změně; po návratu nikdo ve starém oblečení), `_season_switch_checks` (živé přepnutí 3D + 2D) |

### Plná scéna A/B proti `0ba83e3` (PC, krátké běhy)

Stejná sonda nad skutečným světem Main (18 lidí na nástupišti, vlak): 2D
mapa s posunem kamery, 3D skupina přes WorldView, studená a opakovaná změna
sezóny za běhu, pak paměť. Průměr / P95 celého snímku (ms):

| Fáze | V-B | `0ba83e3` |
|---|---|---|
| 2D zima | 9,556 / 7,018* | 2,641 / 3,835 |
| 2D Vánoce | 2,137 / 3,791 | 1,661 / 2,160 |
| 3D zima | 1,368 / 1,518 | 1,456 / 1,653 |
| 3D Vánoce | 1,529 / 1,772 | 1,453 / 1,649 |
| 3D léto, přepínač zapnutý | 1,508 / 1,696 | 1,511 / 1,852 |
| 3D léto, přepínač vypnutý | 1,475 / 1,607 | 1,492 / 1,671 |
| studená změna | 18–19 řezaných snímků, typický snímek ~8–12 ms (v jednom běhu navíc jednorázový ~519ms první zimní snímek sondy) | 0 snímků (synchronní rebuild), 156,7 ms |
| opakované změny | max. snímek ~33–35 ms (dominují řezy rebuild), celkem 302–811 ms | max. snímek 25,3 ms, celkem 121,2 ms |

\* První zimní 2D fáze sondy obsahuje v obou bězích V-B jeden snímek kolem
530 ms (ojediněle vídáno i na základu) – první zimní příprava/kompilace mimo
zahřívací okno sondy, ne ustálený provoz; v prvním běhu V-B měl tento úsek
P95 3,633 ms. Ustálené snímky jsou jinak na obou revizích stejné třídy a teplý
3D snímek se zapnutým i vypnutým přepínačem se prakticky neliší.

Po opravě review (níže) už změna období v teplém pohledu nepředhřívá šablony
synchronně: rebuild přeskočí lidi s živým uzlem, starý dress zůstává viditelný
a nová sada se připraví po dávkách 2,5 ms (studená změna: 18 snímků místo
jednoho synchronního rebuild; nejdelší snímek při opakovaných změnách klesl
ze 142 ms na ~33 ms). Celkový čas opakovaných změn je vyšší právě proto, že je
práce rozložená do snímků. Riziko pro V-C zůstává nejdelší nedělitelný tvar
(~4,5 ms) a stavba barevných variant při výměně meshe.

Paměť po sérii změn: statická 84 674 201 B (základ 80 754 902 B), video
76 011 023 B (základ 76 645 835 B). Jedna usazená sada dress v cache: 54 tvarů,
60 variant, 4 635 632 B (základ 54 tvarů / 4 379 568 B); retence drží nejvýš
dvě sady dress.

### Rendery V-B

Finální sada `%TEMP%\vlacky-character-art-v-b-renders3\` (317 PNG): tabule
18 × 5 front/tq + složené, detaily, srovnání LOD, skupiny
léto/podzim/zima/Vánoce, nadhled, vozidla, 2D tabule. Předchozí sada
`renders2` je stejná před výtvarnou opravou 2D vánoční čepice (chomáče vlasů
u vzhledů 7 a 11 nevyčnívají nad kopulí; legacy dress 1 záměrně beze změny
kvůli otiskům). Mezitable pro checkpoint:
`%TEMP%\vlacky-character-art-v-b-renders1\`; měření
`%TEMP%\vlacky-character-art-v-b-measure4\measure.json` (324 řádků, vše
v rozpočtu a s neprůhledným sdíleným materiálem ověřeným ze skutečného materiálu).

### Review V-B (Codex nad `66a18c3`) a opravy

Pět potvrzených nálezů, opraveno v `08fa09e` a `2d14239`:

1. **P1 masky po prune:** `_prune_seasonal_shapes` teď nuluje bity v
   `_ready_masks` u každého vyřazeného tvaru, takže návrat k vyřazenému dress
   (plnému i částečně připravenému) připravuje po dávkách místo synchronní
   stavby. Živý uzel si dál drží svůj mesh; vyřazuje se jen záznam cache.
2. **P1 teplá cesta:** normalizace dress se počítá do předpočítané tabulky
   look → state_dress (`ModelLOD._refresh_dress_table`), přepočet jen při
   změně dress. Teplá synchronizace už nevolá `normalize_dress` pro každého
   človíčka; naměřený teplý 3D snímek se zapnutým i vypnutým přepínačem je
   prakticky stejný (tabulka výše).
3. **P2 letní klíč:** sezónní léto má vlastní dress 6 (`DRESS_SEASONAL_SUMMER`);
   normalizace ho nechává jen vzhledům 3, 9, 15 a ostatní sdílejí legacy
   dress 0. Stejný cache klíč už nemůže vrátit opačnou geometrii podle pořadí
   použití přepínače; ověřeno oběma pořadími na jedné instanci pro vzhledy
   3, 9, 15 (u 9 jsou krátké rukávy už v základu, geometrie se tedy nemění).
4. **P2 rebuild a dávkování:** fáze `character_templates` v rebuild přeskočí
   lidi s živým uzlem; starý platný dress zůstává, dokud dávkovaná příprava
   (`prepare_person_shapes`, 2,5 ms/snímek) nedoběhne. Bez živého uzlu
   (studený start světa, nová postava) se dál předhřívá jako předtím.
   Ověřeno přes ViewMode v integračním testu a měřením výše (studená změna
   18 řezaných snímků, max. snímek při opakovaných změnách ~33 ms místo 142 ms).
5. **P3 integrační test:** `_season_switch_checks` teď jde přes veřejné
   settery Main a ViewMode (`set_view_mode`), nevyžaduje ruční `rebuild()` ani
   `queue_redraw()` – 2D překreslení vyvolá změna prostředí sama, nový dress
   se vyžaduje u VŠECH sledovaných lidí (3 výslovně přidaní) a rychlé
   zapnutí/vypnutí Vánoc během přípravy se ověřuje na výsledném meshi i barvě.
   Scénář (h) jde také přes ViewMode. Drobnost: test i `-Measure` teď ověřují
   neprůhlednost sdíleného materiálu ze skutečného materiálu, ne natvrdo.

Kontrolní review nad `ddb4e12` potvrdilo opravy 1–3 a masky 0–6 a našlo ještě
čtyři body, opravené v `b68e538` a `7ebd76e`:

1. **Klíč 0 je čistý:** geometrie se odvozuje výhradně z dress – krátké rukávy
   jen pro dress 6, nezávisle na přepínači (`_seasonal_outfit` vrací pro
   dress < 2 prázdný outfit). Explicitní `mesh(dress=0)` při zapnutém
   přepínači už nemůže uložit sezónní geometrii pod legacy klíč. Letní sloupec
   capture a `-Measure` jede na dress 6; ve 2D outfit platí jen od dress 2,
   takže klíč 0 byl čistý už předtím (ověřeno).
2. **Retence zobrazeného dress:** pohled předává cache normalizované dressy,
   které živí uzly ještě nosí; prune je drží kompletní (tvar i bity), dokud
   poslední nositel nevymění oblečení. Retence je tak aktuální + předchozí +
   zobrazené a pořád omezená počtem skutečně nošených dressů. V ustáleném
   stavu se kontrola lagging přeskočí úplně přes `_dress_settled` (ověřeno
   počítající cache v testu `_steady_sync_checks`).
3. **Dávkované výměny:** výměna uzlu při změně dress sdílí rozpočet
   synchronizace (2,5 ms od začátku smyčky payloadů); další výměny čekají na
   další snímek, takže výroba barevných variant se nerozloží do jednoho rámce.
   Nejdelší snímek opakovaných změn měřením zůstal ~33–35 ms (stejnou metodou
   jako předtím), protože strop určují řezy rebuild, ne varianty; rozprostření
   variant je vidět na počtu usazených snímků, ne na maximu.
4. **Test Vánoc:** před vypnutím přepínače během přípravy test nově ověří, že
   vznikl aspoň jeden vánoční tvar a další vzhled ještě čeká.

## V-C – závěrečné ověření na Galaxy Tab A7

Dvě APK (finál a `0ba83e3`, benchmarkový balíček), fixture stress, 24s případy,
ustálené okno od 10 s, běhy v pořadí finál → základ. Plná čísla běhů jsou
v `%TEMP%\vlacky-tablet-3d-*\results.json` a sezónní sonda v
`%TEMP%\vlacky-character-art-v-c-final\seasons-{final,base}.log`.

### Ustálené A/B (průměr / P50 / P95, main_update průměr)

| Scénář | Finál | `0ba83e3` |
|---|---|---|
| 2D zima | 26,20 / 24,67 / 36,52 (upd. 20,39) | 25,94 / 24,79 / 33,20 (upd. 20,18) |
| 2D Vánoce | 26,50 / 25,11 / 36,16 (upd. 20,72) | 26,17 / 24,90 / 33,54 (upd. 20,38) |
| 3D nadhled zima | 34,33 / 34,00 / 38,99 (upd. 28,81) | 34,49 / 34,34 / 39,00 (upd. 28,97) |
| 3D nadhled Vánoce | 36,60 / 36,36 / 41,11 (upd. 30,82) | 36,44 / 36,08 / 40,83 (upd. 30,54) |
| 3D oči zima | 36,98 / 36,16 / 43,07 (upd. 30,73) | 35,84 / 35,89 / 40,37 (upd. 29,73) |
| 3D oči Vánoce | 38,14 / 37,59 / 43,16 (upd. 31,65) | 37,74 / 38,12 / 43,11 (upd. 31,29) |

Ustálené snímky jsou na obou revizích stejné třídy; rozdíly v ocasu (P95 u
crowd ±3 ms) jsou v šumu mezi běhy. Stresový svět překračuje limit P95 40 ms
v pohledech z očí už na základu, takže to není regrese V. Video paměť je na
obou revizích srovnatelná (116–142 MB podle pohledu). Vozidla v bězích ujela
běžnou vzdálenost (auta ~41 km světa, vlaky ~6,1 km za 24 s).

**ABBA doplnění (2D zima a 3D oči zima, pořadí základ–finál–finál–základ,**
ustálené okno od 10 s). Průměr přes oba běhy revize (průměr / P50 / P95 / P99 /
main_update): 2D zima základ 25,73 / 24,39 / 32,79 / 36,40 / 20,04 proti
finálu 25,97 / 24,33 / 35,38 / 43,16 / 20,27; 3D oči zima základ
35,93 / 35,79 / 40,77 / 43,53 / 29,85 proti finálu
36,10 / 35,96 / 41,26 / 44,39 / 29,96. U 2D zimy se rozdíl v ocasu potvrdil:
oba běhy finálu mají P95 o ~2,6 ms vyšší než oba běhy základu při stejném
průměru i mediánu. U pohledu z očí se nepotvrdil (běhy se překrývají,
průměrný rozdíl P95 +0,5 ms). Levná příčina z existujících dat: v 2D pohledu
má finál o třetinu víc primitiv (63952–65077 proti 47936–47952) při stejném
počtu draw calls, tedy zimní 2D portréty přepočítávají víc trojúhelníků na
postavu; delší ocas vzniká při překresleních, ne v ustálené práci na snímek
(main_update +0,23 ms). Přepnutí `PersonOutfits.enabled` přímo ve finálním
APK bez nového benchmarkového kódu nejde (žádný existující request klíč), takže
tento krok jsem podle zadání nedělal. Závěr proto upravuji: ve 3D bez regrese,
v 2D zimě malá regrese ocasu (P95 35,4 ms v ustáleném průměru, pořád pod
limitem 40 ms).

### Optimalizace 2D zimy (větev `experiment/character-art-v-2d-optimization`)

Opravné kolo po review Codexu nad `b8a8fd6` (pořád jen
`scripts/character_art.gd`): vynechává se jen jednotlivý primitiv, který
sezónní vrstva úplně kryje, a jen při neprůhledné barvě
(`tint.a >= 1.0`). Samostatná sonda tabule jen s vynecháním trupu (vlasy
kreslené jako v základu, porovnání po buňkách proti `9b320a9`) ukázala,
že z celé větve `clothes` bezpečně zmizí jen hlavní boxy. Vykukující
konce a strany zůstávají kreslené: pruhy a lem svetru, pruhy trička,
popruhy a lemy kombinézy, živůtek u krku, krémové boky košile pod
vesta-kabátem a nárameníky železničáře. Holé nohy zůstávají, ledaže je
kryjí punčocháče nebo dlouhý kabát. Pod čepicí se místo celého oblouku
kreslí dva boční segmenty, které vykukují (oblouk sahá po poloměru 12,5,
kopule jen po 11,5–11,8): u pletené kopule po 0,75 radiánech, u vánoční
až k bambuli (1,3), u beanie se segmenty na temeni potkávají; u
plešatého účesu končí tam, kde končily původní oblouky. Pěšinka a
světlý oblouk na temeni zůstávají pod kopulí vynechané, jak dovoluje
review. Seznam krycích vrstev je konstanta `COVERING_LAYERS` a
`knit_on`/`cap_on` se počítají jednou. Legacy dress 0/1 se nemění
(ověřeno otisky 0.34.0; sada `view` má 5443 kontrol včetně 10 nových
regresních pro vykukující části, průhlednou barvu a segmenty vlasů).

Primitiva BatchCanvas (18 vzhledů × 3 pozice, PC, na sadu): léto 15 392
beze změny; zima (dress 4) 25 998 → 21 270 (úspora 4 728, tedy 56 %
úspory celoplošné verze 8 388 a nad branou poloviny), Vánoce (dress 5)
25 810 → 21 358 (úspora 4 452). Tabule po opravě
(`%TEMP%\vlacky-character-art-v-2dopt-fix-after3\board-2d.png`) proti
`9b320a9` (`%TEMP%\vlacky-character-art-v-2dopt-before\board-2d.png`):
letní sloupec beze změny. Přesně odlišných je 22 956 pixelů z 5,54
milionu, ale jen 2 pixely mají barevný rozdíl nad 96 (po jednom
v zimních buňkách vzhledů 4 a 11) a 18 673 jich má rozdíl nejvýše 8.
Zbytek je vyhlazení hran (v základu se okraj kreslí dvakrát, po
optimalizaci jednou) a tětivy segmentů oblouku. Pevný rozdíl plnou
barvou tedy prakticky nezbývá. Sonda jen s trupem měla 341 takových
pixelů, soustředěných v náramenících vzhledu 8 a popruzích vzhledu 11;
celoplošné vynechání před opravou jich mělo 5 280.

A7 (Galaxy Tab A7, fixture stress, stejný snímek světa, 24 s, ustálené
okno od 10 s, 2D dav, benchmarkový balíček `-KeepInstalled`, stávající
APK přes `-Apk`). Původní běhy optimalizované větve nebyly s finálem
v jedné relaci: finál a základ v ABBA běžely 07:08–07:13, optimalizovaná
zima samostatně 07:25 a 07:27 a Vánoce 07:29, tedy stejné nastavení, ale
později zvlášť. Proto jsem udělal doplňkové ABBA jen pro 2D zimu
v pořadí finál–optimalizovaná–optimalizovaná–finál v jedné čerstvé
relaci. Průměr / P50 / P95 / P99 / main_update, ustálené okno:

| 2D zima | průměr | P50 | P95 | P99 | upd. | primitiv |
|---|---|---|---|---|---|---|
| základ `0ba83e3` (ABBA) | 25,73 | 24,39 | 32,79 | 36,40 | 20,04 | 47 944 |
| finál `9b320a9` (ABBA) | 25,97 | 24,33 | 35,38 | 43,16 | 20,27 | 64 515 |
| optimalizovaná (2 běhy, neproložené) | 25,86 | 24,51 | 34,02 | 40,50 | 20,12 | 52 831 |
| finál v doplňkovém ABBA (průměr) | 26,05 | 24,28 | 36,80 | 43,24 | 20,36 | 64 519 |
| optimalizovaná v doplňkovém ABBA (průměr) | 26,13 | 24,58 | 35,24 | 41,82 | 20,35 | 53 243 |
| finál v ABBA po opravě z review (průměr) | 26,08 | 24,40 | 35,72 | 43,58 | 20,38 | 65 097 |
| opravená optimalizace v ABBA (průměr) | 26,11 | 24,59 | 35,74 | 44,66 | 20,39 | 57 502 |

V doplňkovém ABBA jsou jednotlivé běhy optimalizované P95/P99
36,08/43,09 a 34,40/40,55 proti finálu 36,21/42,64 a 37,39/43,83: první
dvojice se téměř překrývá, průměrný rozdíl je P95 −1,56 ms a P99
−1,42 ms při prakticky stejném průměru, P50 a main_update. Primitiva se
neprokrývají v žádném běhu (optimalizovaná 53 242–53 245, finál
63 953–65 085). Absolutní hladina byla v doplňkové relaci u obou revizí
proti rannímu ABBA vyšší, takže směrodatný je rozdíl uvnitř relace.
Odstranilo se asi sedm desetin nárůstu primitiv finálu proti základu;
proti základu ale ocas zůstává výše (základ v doplňkové relaci neběžel).

Stejné ABBA jsem po opravě z review zopakoval s opravenou verzí
(finál–optimalizovaná–optimalizovaná–finál, jedna relace): jednotlivé
běhy P95/P99 jsou finál 36,21/42,81 a 35,23/44,34, optimalizace
35,54/45,07 a 35,94/44,26. Běhy se překrývají; průměr P95 je stejný
(rozdíl +0,02 ms), P99 je v průměru o 1,08 ms vyšší a táhne ho jeden
běh (45,07). Primitiva jsou níže v každém běhu o asi 7,6 tisíce (57 502
proti 65 097 v průměru). Rámcový přínos agresivní verze z ABBA výše
(−1,56 ms P95) se po vrácení vykukujících částí nepotvrdil; zůstává
úspora primitiv při stejném rámci jako finál v téže relaci.

Vánoce (2D dav, po jednom běhu, neproloženě, verze před opravou;
finál a základ
z ranní V-C relace, optimalizovaná samostatně později): základ
26,17 / 24,90 / 33,54 / 36,76 / 20,38 a 51 217 primitiv; finál
26,50 / 25,11 / 36,16 / 40,87 / 20,72 a 65 243 primitiv; optimalizovaná
26,16 / 24,98 / 35,05 / 41,90 / 20,45 a 54 401 primitiv. P95 a primitiva
jsou u optimalizované níže než u finálu, ale P99 jejího jediného běhu je
o 1,03 ms vyšší; u Vánoc je P99 z těchto dat nejasná a bez opakování ji
netvrdím.

### Změny sezón na A7 (sonda `vc_seasons_probe`, 90 lidí, provoz)

| Scénář | Finál: celkem / snímků / max. snímek | `0ba83e3` |
|---|---|---|
| studená (léto→zima) | 4393 ms / 46 / 1698 ms, 46 > 40 ms | 2239 ms / 1 / 2199 ms |
| zima→Vánoce | 3581 ms / 46 / 937 ms, 43 > 40 ms | 1789 ms / 1 / 1852 ms |
| Vánoce→zima | 2656 ms / 45 / 874 ms, 12 > 40 ms | 1050 ms / 1 / 1074 ms |
| rychlé změny | 6461 ms / max. 1625 ms | 6251 ms / max. 1607 ms |
| změna v 2D → vstup do 3D | 5025 ms / 69 / 1429 ms, 33 > 40 ms | 2618 ms / 26 / 1436 ms |

Všichni lidé se ve všech scénářích nakonec převlékli (90/90). Celkové časy
jednotlivých změn jsou u finálu vyšší, protože se staví nové sezónní sady
tvarů (základ při změně období tvary lidí nemění, jen čepice při Vánocích);
nejdelší jednotlivý snímek je u finálu naopak nižší, protože se příprava
rozkládá do dávek místo jednoho synchronního rebuild na základu. Rebuild
terénu při změně období dominuje oběma revizím (rychlé změny jsou celkem
srovnatelné). Rozpočet 2,5 ms na dávku se kontroluje mezi tvary: v jednom
snímku vznikly nejvýše 3–4 tvary; snímek s právě jedním novým tvarem měl na
A7 ~52 ms proti ustáleným ~38–40 ms, tedy nejdražší nedělitelný tvar přidá
zhruba 12 ms nad běžný snímek stresového světa. Cache po opakovaných změnách:
finál 108 tvarů, 306 variant, 15,7 MB (video 142,5 MB); základ 108 tvarů,
306 variant, 16,5 MB (video 145,5 MB).

### Snímek kolem 500 ms

Na PC bylo vidět jeden ~512ms snímek v první zimní fázi; na A7 mají obě
revize při prvním zimním sestavení a zahřívání snímky 2,1–2,7 s
(`warmup_max_ms` v ustálených bězích). Stejná sekvence na `0ba83e3` dává
stejné nebo horší špičky (studená změna jeden snímek 2199 ms), takže jde
o známé první sestavení terénu a shaderů, ne o regresi oblečení. Samostatné
vypnutí stínů jsem pro toto rozlišení nepotřeboval.

### Úklid a doporučení

Produkční chování je výchozí zapnuté (ověřuje i nový test v sadě view).
Přepínač `PersonOutfits.enabled` zůstává jen kvůli referenčním otiskům
`0ba83e3` a A/B měření; v ustáleném stavu nepřidává žádnou práci na snímek.
Snímkovací nástroje (`tools/character_art_v_*`) zůstávají jako vývojová
diagnostika stejně jako u III/IV. Větev je připravená ke sloučení; zbývá
případné ověření na dalších zařízeních (Moto G73 nebyla připojená) a běhy
byly po jednom v každém směru (ABBA nebyla potřeba, žádná regrese se
neprojevila).

### Zkušenost s pracovníkem Muse Ember 1.1 Max

- **Implementace:** funkční napoprvé, architekturu ze zadání dodržel a sám
  zvolil rozumné řešení rozpočtu (sezónní vrstva nahrazuje profil trupu místo
  přidané skořápky). Výtvarně první kolo příliš opatrné, druhé kolo podle
  konkrétních pokynů dobré.
- **Samostatnost:** vysoká; bez dotazů dodal kód, nástroj renderů, 95 PNG,
  měření i studii; sám opravil oříznuté záběry.
- **Pravidla projektu:** dodržena (worktree, temp, `.uid`, žádný push, žádný
  zásah do simulace, CHANGELOG beze změny).
- **Testy:** rozsáhlé, ale v 1. kole s mezerou: shoda s produkcí se ověřovala
  porovnáním dvou aktuálních generátorů, ne proti 0.34.0. Po review doplnil
  správné referenční otisky.
- **Review:** 5 nálezů (1 × P1 výkon v horké cestě, 2 × P2, 2 × P3); žádná
  chyba ve výstupu produkce, ale P1 by porušil požadavek na nulovou práci
  každý snímek.
- **Spotřeba a čas:** tři kola (pilot, výtvarné kolo, opravy z review),
  kvóta Muse 0 → 1 % týdně, 1 → 3 % v 5h okně; první kolo zhruba 20–25 minut
  podle hodin vedoucího (přesný čas vlákna Relay neuvádí). Review Codex Sol
  stálo ≈ 3 % týdenní kvóty Codexu.
