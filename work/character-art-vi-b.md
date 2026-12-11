# Character Art VI-B – animace všech človíčků

Větev `experiment/character-art-vi-b-people` ze schválené revize `683ed67` (VI-A4).
Animace zůstávají ve výchozí konfiguraci **vypnuté** (požadavek `off`); vypnutý stav
je shodný s dosavadním chováním. Profil švihu `cubic`, krok 3D animace 0,35 m,
bez naklánění trupu, LOD 0/1 animované, LOD 2 statické, stíny nohou zapnuté.

## Etapa A – audit (všech 18 vzhledů × sezónní varianty × LOD × technika)

Auditní sonda `tools/vi_b_audit.gd` (headless, skutečné tvary přes
`CharacterModels.person_shape` s pečeným UV2) prošla **324 kombinacemi**
(18 vzhledů × normalizované oděvy 0/1/2/3/4/5/6 × LOD 0/1/2):

- **Příslušnost částí:** každý vrchol LOD 0/1 nese kód 0–6; žádné neoznačené vrcholy
  v oblasti bot (pod y = 0,085), žádné vrcholy na špatné straně (z znaménko vs. kód),
  nohy i ruce přítomny ve všech kombinacích. Štítky se dědí z lathe staveb:
  boty+nohy (včetně vysokých bot a punčocháčů) 1/2, rukávy 3/4, sukně šatů a lem
  zimního kabátu 5/6 (dělení podle znaménka z až ve `_walk_uv`), zbytek tělo.
  Batoh, zástěra, šála, čepice, uniforma, vesta, lacl a detaily jsou správně
  v těle (statické v obou technikách, mimo rozsah chůze rukou u pevných částí).
- **Rozpočty:** maximum trojúhelníků LOD 0 = 2494 (limit 2500), LOD 1 = 498 (500),
  LOD 2 = 100 (100) – beze změny geometrie.
- **Determinismus:** dvojí sestavení každého tvaru je bitově shodné (pole).
- **Rozdělení pro pevné části:** `split_rigid_mesh` je úplné ve všech
  kombinacích (tělo+obě nohy = zdroj, žádné prázdné přihrádky).
- **Kontakt se zemí:** přepočet deformace (shader vahami, pevné části plným
  úhlem) nad skutečným meshem v rozsahu švihu −1…1: nejnižší bod drží neutrál
  v obou technikách ve všech kombinacích (žádné proniknutí ani drift nad tolerancí).
- **Průniky nohou do lemu:** číselná sonda (průřezová elipsa trupu po 1 cm) hlásí
  u LOD 0 s úzkým lemem (oděvy 0/1/3/6 u vzhledů 0, 1, 3, 5, 7, 9, 10, 11, 13, 14, 15,
  16, 17) špičku nohy mimo elipsu lemu při extrémech. Cílené rendery
  (`--vi-b-pierce`, vzhledy 0, 1, 2, 6, 8, 9 × oděv 0/4 × obě techniky × pohledy
  zepředu/zezadu/z boku/ze tří čtvrtin, fáze extrém a míjení) ale žádný viditelný
  průnik neukazují: překrytí leží v pásu lemu pod okrajem pásku (y < 0,15), který
  má barvu kalhot stejnou jako nohy, takže v klidu ani v kroku nevystoupí jiná
  barva ani hrana. Široké lemy (sukně šatů, zimní kabát) sondu splňují beze zbytku.
- **Hlavní mezera:** pevné části byly omezeny pilotem na 3 konfigurace
  (`PersonWalk.rigid_pilot_ok`: vzhled 0 oděv 0, vzhled 2 oděv 0, vzhled 0 oděv 4/5).
  Geometrie i štítky jsou přitom univerzální (viz výše), takže rozšíření je
  odstranění brány, ne nový katalog. Shaderová cesta pilot omezený nemá a na
  všech vzhledech už běží.

Rozhodnutí k sukni a kabátu (podrobně v etapě B): sukně/kabát se v pevném režimu
neanimuje jako nohy – zůstává v těle a nohy pod ním švihají plnou amplitudou
(široký lem je pojme, viz měření výše); ve shaderu lem následuje svou nohu
vahou ≤ 0,45 (stávající chování pilotu beze změny).

Limity animace: jediná produkční konstanta je `PersonWalk.MAX_ANIMATED = 32`
(`scripts/view3d/person_walk.gd`), čtená na jediném místě volby slotů ve
`WorldView._refresh_walk_slots`. Nový kód (testy, nástroje) ji čte jen odtud,
aby ji VI-A5 mohl nahradit nastavitelnou hodnotou bez zásahu sem – viz
„Společná rozšíření pro pozdější integraci“ v závěrečné části.

## Etapa B – odstranění pilotní brány

Pevné části už nejsou omezeny na tři pilotní konfigurace: smazána je
`PersonWalk.rigid_pilot_ok` i její dvě použití ve `WorldView` (kandidáti
slotů a čítač jdoucích pro přeskočení syncu). Žádná jiná změna geometrie
nebyla potřeba – štítkování částí bylo univerzální už předtím (etapa A).
Sukně a kabát: v pevném režimu zůstávají v těle (statické) a nohy pod
jejich širokým lemem švihají plnou amplitudou; ve shaderu lem dál
následuje svou nohu vahou ≤ 0,45 podle výšky (beze změny pilotu).
Odstraněním brány odpadlo i jedno testování metadat na jdoucí postavu
v horké cestě syncu.

## Etapa C – automatické testy

Do `tests/character_lod_checks.gd` (sada `view`) přibyly kontroly:

- **Matice VI-B** (`_vi_b_matrix_checks`): všech 18 vzhledů × všechny
  normalizované oděvy × LOD 0/1/2 – rozpočty trojúhelníků (2500/500/100),
  přítomnost UV2 jen v LOD 0/1, čistá příslušnost částí a strany (nohy,
  ruce, hlava bez kódu, žádné tělo pod y = 0,085), bezztrátové rozdělení
  pro pevné části, kontakt se zemí oběma technikami při švizích
  −1/−0,5/0/0,5/1 nad skutečnými meshy a shoda shader × rigid
  v plnovážných vrcholech nohou. Dále všechny barvy `TRAIN_COLORS`
  sdílejí tytéž pozice/UV2 tvaru a dělí se bezztrátově.
- **Živý pohled:** dříve nepilotní vzhled 1 dostává v rigid režimu
  pivoty; po přepnutí na shader nese shaderový materiál bez pivotů;
  změna sezóny za chůze v rigid režimu vymění oděv, uvolní starý model
  i pivoty a všichni držitelé slotů zůstávají platní.
- Reverzní ověření: s vrácenou pilotní branou (revize `683ed67`) padají
  právě kontroly „formerly non-pilot look“ a sezónní výměny; s dočasně
  odstraněným štítkováním nohou katalogových vzhledů padá celá matice
  VI-B (příslušnost, rozdělení, kontakt i barvy). S opravami sada `view`
  prochází: 5545 kontrol.

## Etapa D – integrace a cache

- **Cache churn na skutečných variantách** (`_vi_b_cache_churn_checks`):
  100 různých zdrojových meshů (vzhledy × oděvy × LOD 0/1 × 2 barvy)
  prochází pomocníkem střídavě chůze→usazení; odvozená cache drží
  ≤ 64 položek, každé usazení vrací jediný zdrojový mesh na téže instanci,
  zachovaný zdroj sdílí tytéž podmeshe bez přestavby a explicitní uvolnění
  cache snižuje. Stávající jednotkové kontroly dál kryjí připnutí živého
  držitele, odložené uvolnění po odchodu posledního držitele a vazbu
  na životnost varianty v LRU (540) – beze změny.
- **Živý uniformní vzhled 8:** nasazení pivotů, skrytí v pohledu z očí
  (jeden mesh) a návrat, přechod LOD 0→2 (jeden prostý mesh) a zpět na
  LOD 0 (pivoty zpět) za chůze v rigid režimu.
- Ostatní integrační body (rozběh/zastavení, zatáčení, LOD přechody
  pilotů, pohled z očí, přepínání technik za běhu, Zpět/Znovu a
  uložení/načtení přes nedotčenou simulaci, reset generace) kryjí
  stávající kontroly sad `view`/`world_store`/`Play` z VI-A – VI-B je
  nemění, jen rozšiřuje množinu vzhledů, které jimi procházejí.
  Sedící postava ve vozidle cestu nechodí už z návrhu DTO
  (`walking` jen při skutečné chůzi po trase), proto v pevném režimu
  nedostává pivoty stejně jako ve shaderu; zvlášť se neotestovává.

## Etapa E – vizuální výstupy a měření (PC)

Vše v `C:\Users\drad\AppData\Local\Temp\vlacky-vi-b-people\` (ověřeno,
soubory existují; mimo repozitář):

- **Kontaktní tabule** `vi-b-boards\` – 3456 snímků: 18 vzhledů × všechny
  normalizované oděvy (každé období, které daný vzhled skutečně nosí,
  včetně vánočního 5 a letního sezónního 6) × LOD 0/1 × shader/rigid ×
  pohled zepředu/zezadu/z boku/ze tří čtvrtin × fáze extrém kroku a míjení
  (klidová póze má tentýž švih 0). `view.model_lod_enabled = true`,
  herní světlo. Montáže: `sheet-front-rigid.png` (všech 18 vzhledů),
  `sheet-side-shader-vs-rigid.png`, `sheet-seasons-rigid-side.png`,
  `sheet-skirt-coat-detail.png`. Na tabuli je u všech vzhledů vidět
  čistý krok bez protržení látky; u sukní a kabátů vycházejí nohy pod
  lemem, u shaderu se lem lehce nese s nohou, u pevných částí zůstává
  klidný. Vizuální shodu klidové pózy měří **diff po buňkách**:
  shader vs. rigid při švihu 0 se liší průměrně v 3,0 % pixelů snímku,
  nejhorší buňka 6,2 % (zadní pohled, vánoční oděvy; koncentrace na
  bílém pásku vánoční čepice), maximální rozdíl 115/255. Jde o známé
  omezení ručního shaderu proti standardnímu materiálu z VI-A
  (pevné části mají v klidu přesně tentýž materiál i geometrii jako
  vypnutý stav); na herní vzdálenost je páska malá, na kterou míru to
  vadí v těsném přiblížení, posuzuje uživatel.
- **Videa** `video\` (mp4, ~17,4 s, herní osvětlení, LOD zapnuté):
  `vi-summer-shader/rigid`, `vi-skirt-shader/rigid`,
  `vi-winter-shader/rigid`, `vi-christmas-shader/rigid`,
  `vi-village-shader/rigid` (vesnice z nadhledu, 6 chodců se střídáním
  vzhledů) a párové `vi-pair-summer/skirt/winter/christmas/village.mp4`
  (shader vlevo, rigid vpravo; páry jsou dva po sobě jdoucí záznamy
  téže trasy, ne synchronní záběr).
- **Měření** (`--measure-vi-b`, PC, herní nadhled, 32 jdoucích se
  střídáním všech 18 vzhledů a barev, segmenty static/shader/rigid
  oběma směry): static P50 6,19–6,33 ms, shader 7,44–7,94 ms,
  rigid 7,93–9,39 ms; `view.sync` P50 static 1,4 ms, shader 2,3–2,5 ms,
  rigid 2,8–3,2 ms; draw calls static/shader ~725, rigid 1044 (+320,
  tj. +10 na postavu); cache osob 6,23 MB static / 6,97 MB shader /
  7,52 MB rigid, z toho odvozené pevné části 32 zdrojů = 548 900 B;
  video paměť 98,4 / 98,9 / 99,2 MB. Směr rozdílů je konzistentní
  s VI-A2 (rigid o něco dražší než shader, oba nad statickým během);
  čísla jsou z jednoho běhu A/B/C/C/B/A na tomto PC, ne z mobilu.

## Souhrnná tabulka kombinací

108 dvojic vzhled × normalizovaný oděv (oděv 0 = prostý/souhrnný,
1 = vánoční čepice na prostém, 2 = jaro, 3 = podzim, 4 = zima,
5 = Vánoce, 6 = letní sezónní oblečení – jen vzhledy 3, 9, 15).
Všechny běží oběma technikami v LOD 0 i 1 a staticky v LOD 2:

| Vzhled | Oděvy | Vzhled | Oděvy |
|---|---|---|---|
| 0 | 0 1 2 3 4 5 | 9 | 0 1 2 3 4 5 6 |
| 1 | 0 1 2 3 4 5 | 10 | 0 1 2 3 4 5 |
| 2 | 0 1 2 3 4 5 | 11 | 0 1 2 3 4 5 |
| 3 | 0 1 2 3 4 5 6 | 12 | 0 1 2 3 4 5 |
| 4 | 0 1 2 3 4 5 | 13 | 0 1 3 4 5 |
| 5 | 0 1 2 3 4 5 | 14 | 0 1 3 4 5 |
| 6 | 0 1 2 3 4 5 | 15 | 0 1 2 3 4 5 6 |
| 7 | 0 1 2 3 4 5 | 16 | 0 1 2 3 4 5 |
| 8 | 0 1 3 4 5 | 17 | 0 1 2 3 4 5 |

Celkem 324 kombinací tvarů (108 × LOD 0/1/2): příslušnost částí,
rozpočty, determinismus, úplnost rozdělení a kontakt oběma technikami
ověřeny auditní sondou i maticí v sadě `view` (viz etapa A/C).

Geometrické rozpočty zůstávají původní smlouvy a všechny tvary do nich
zapadají s rezervou: maximum 2494/2500 trojúhelníků v LOD 0, 498/500
v LOD 1, 100/100 v LOD 2. Cache osob LRU 540 variant a odvozená cache
pevných částí 64 zdrojů (FIFO s připnutím živých) se nemění; naměřené
velikosti viz etapa E. Vypnutý stav (`off`, výchozí) je beze změny:
tvar bez UV2, žádná nová instance/materiál/uzel – kryje stávající
kontrola vypnutého šablony i kontrola běhu s `off` v sadě `view`.

## Společná rozšíření pro pozdější integraci

- **Limit animovaných instancí (VI-A5):** jediná produkční konstanta je
  `PersonWalk.MAX_ANIMATED = 32` v `scripts/view3d/person_walk.gd`;
  čte ji jediné produkční místo – volba slotů ve
  `WorldView._refresh_walk_slots`. Nový kód VI-B (testy, nástroje)
  čte limit výhradně odtud. VI-A5 tak může konstantu nahradit
  nastavitelnou hodnotou (např. z `RenderOptions`) na tomto jediném
  místě a nikde jinde není co měnit; pomocník sám limit nečte.
- **Zrušená pilotní brána:** `PersonWalk.rigid_pilot_ok` ani
  `WorldView._rigid_pilot_ok` už neexistují. Způsobilost pevných částí
  rozhoduje jen mesh (UV2 kódy částí a úplnost rozdělení
  `PersonWalk.split_rigid_mesh`). Metadata `character_look` /
  `character_dress` na modelu zůstávají (diagnostika, budoucí rozhodnutí
  po vzhledech), ale nic je už nebrání.
- **Sukně/kabát (rozhodnutí):** společný zdroj geometrie se nemění.
  Ve shaderu lem (kódy 5/6) následuje svou nohu vahou ≤ 0,45 podle
  výšky; v pevných částech zůstává lem v těle a nohy pod ním švihají
  plnou amplitudou. Obě chování jsou u pilotů schválená z VI-A2/A3
  a etapa A/E potvrzuje, že široké lemy (šaty, kabát) je pojmou bez
  protržení ve všech čtyřech pohledech; úzké prosté lemy překrývají
  nohu jen v pásu v barvě kalhot (neviditelné).
- **Nástroje pro další etapy:** `--vi-b-boards`, `--vi-b-pierce`,
  `--vi-b-videos`, `--vi-b-village`, `--vi-b-village-rigid`,
  `--measure-vi-b` v `tools/character_walk_capture.gd` a auditní sonda
  `tools/vi_b_audit.gd` (matice × kontakt × průniky v jednom běhu)
  jsou připravené k opětovnému použití, např. pro zvířátka VI-C;
  zvířecí modely by pro pevné části potřebovaly vlastní štítkování
  částí ve svém zdroji geometrie (společný `ShapeSink` je dnes
  v `person_model.gd`) – to je samostatné společné rozšíření, ne součást
  VI-B.
- Žádná změna architektury, simulační, ukládací ani výchozí
  konfigurace; změna viditelná hráči při výchozí konfiguraci nevzniká
  (animace zůstává vypnutá), proto se `CHANGELOG.md` nepřidává záznam.

## Rizika a neověřené body

- **Mobil:** výkon obou technik na zařízeních se z VI-B nedokazuje
  (zadání: jen PC). Rigid nově platí pro všech 18 vzhledů, takže počet
  odvozených zdrojů v cache i přestaveb při střídání vzhledů/ročních
  období je větší než u pilotů – hranice 64 a připnutí to drží omezené
  (ověřeno na PC churnem), cenu přestaveb na slabém mobilu změří až
  VI-A5/A7-type běhy.
- **Klidová věrnost shaderu:** známý rozdíl ručního shaderu proti
  standardnímu materiálu (VI-A) je na bílém pásku vánoční čepice
  v těsném přiblížení viditelný (viz diff v etapě E); pevné části jsou
  v klidu přesné. Oprava by znamenala měnit schválený shader – mimo
  rozsah VI-B, k posouzení uživatelem na tabulích.
- Páry shader/rigid ve videích jsou po sobě jdoucí záznamy, ne
  synchronní záběr; pozice chodce se proto mezi stranami drobně liší.
- LOD 2 zůstává statický a ruce u pevných částí statické – záměr
  schválené architektury, ne nedodělek. Sedící/nastupující postavy
  nechodí (návrh DTO), zvlášť pro VI-B netestováno nad rámec
  stávajících sad.

## Evidence práce

Etapy: A audit 404b46a, B brána 2dccf99, C testy e0b3455,
D integrace 47f69a9, E média 8de3dc1. Sada `view` prošla po etapě C
i D (5547 kontrol); reverze obou opravných zásahů padají na nových
kontrolách (viz etapa C). Plný běh viz závěrečná zpráva.
Čas: ~23:50–00:45 (etapy A–E plus závěrečná dokumentace);
opravná kola v sadě `view`: vyřešeny 3 nálezy vlastních testů
(kamera/LOD 2 za kamerou, uvolněný uzel == null, chybějící payload
při zachycení) – produkční kód kvůli nim měnit nebylo třeba.
