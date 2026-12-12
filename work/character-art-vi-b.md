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
- **Kontakt se zemí:** nejnižší bod drží neutrál ve všech kombinacích
  (žádné proniknutí ani drift nad tolerancí), počítáno přesněji od
  opravného kola: shader jako CPU referenční přepočet deformace (vahami;
  nedokazuje znaménka GLSL ani uniformy pivotu – ty kryjí kontroly
  uniformy/pivotů a rendery), pevné části z výsledných podmeshů
  `split_rigid_mesh` po aplikaci skutečných transformací pivotů
  (`Rig.limb_transform`), takže chybně přiřazený trojúhelník nebo otočené
  znaménko pivotu kontrolu shodí.
- **Průniky nohou do lemu:** eliptická číselná sonda (průřez trupu po
  1 cm; počítá jen nohy v pevné technice, plným úhlem) hlásí u LOD 0
  s úzkým lemem (oděvy 0/1/3/6 u vzhledů 0, 1, 3, 5, 7, 9, 10, 11, 13, 14,
  15, 16, 17) špičku nohy mimo elipsu lemu při extrémech. Cílené rendery
  (`--vi-b-pierce`, po opravném kole: 13 párů vzhled × oděv vč. vzhledu
  17 a podzimního oděvu 3, obě techniky, čtyři pohledy, fáze 0 / 0,25 /
  0,5 / 0,75 / 1,0 – oba extrémy i obě míjení) v žádném zachyceném
  snímku viditelný průnik neukazují; překrytí podle sondy leží v pásu
  lemu pod okrajem pásku (y < 0,15), který má barvu kalhot stejnou jako
  nohy. Závěr „bez viditelného průniku“ se vztahuje jen na skutečně
  zachycené pózy a pohledy. Široké lemy (sukně šatů, zimní kabát) eliptickou
  sondu splňují beze zbytku.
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
  −1/−0,5/0/0,5/1 (shader referenčním přepočtem, rigid z podmeshů
  splitů pod produkčními pivoty) a shoda shader × rigid v každém
  plnovážném vrcholu nohou všech LOD 0/1 oděvů, s asertovaným počtem
  porovnání (po opravném kole). Dále všechny barvy `TRAIN_COLORS`
  sdílejí tytéž pozice/UV2 tvaru a dělí se bezztrátově – prostý oděv
  LOD 0 a zimní/vánoční oděv LOD 1.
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
  střídáním všech 18 vzhledů a barev; po opravném kole každý vzorek
  zaznamenává držitele slotů, efektivní techniku a počty LOD 0/1 –
  ve všech segmentech držitelé 0/32/32/32/32/0, technika souhlasí,
  animovaných figur v LOD 0/1 po celou dobu 32, figur celkem v LOD 0/1
  34). Původní běh (bez per-vzorkových počtů) hlásil překrývání P50
  shader × rigid už na 0,01 ms (shader 7,938 vs. rigid 7,929) –
  směr shader < rigid z něj jako samostatný závěr neplyne. Opakovaný
  běh ABBA (surový log `measure-vi-b.log` v téže složce médií; časy
  snímků navíc nesou režii per-vzorkového počítání payloadů a
  `model_lod.update`, časovač syncu obaluje jen `view.sync`):

  | seg | režim | P50/P95 snímku (ms) | P50/P95 `view.sync` (ms) | draw calls |
  |---|---|---|---|---|
  | 0 | static | 7,615 / 8,230 | 1,649 / 1,791 | 726 |
  | 1 | shader | 8,980 / 9,946 | 2,699 / 2,959 | 724 |
  | 2 | rigid | 9,557 / 10,307 | 3,234 / 3,458 | 1044 |
  | 3 | rigid | 9,540 / 10,320 | 3,207 / 3,454 | 1044 |
  | 4 | shader | 8,441 / 9,397 | 2,582 / 2,802 | 724 |
  | 5 | static | 7,755 / 8,278 | 1,690 / 1,870 | 724 |

  Rozdíl draw calls rigid − static je +320 za celou scénu; „+10 na
  postavu“ je přepočet tohoto rozdílu změřených 32 animovaných figur,
  ne přímé měření na jednu postavu (draw calls jsou celosnímkové).
  Cache osob 6,23 MB static / 6,97 MB shader / 7,52 MB rigid; pevné
  části 32 zdrojů = 548 900 B; video paměť 98,4 / 98,9 / 99,2 MB.
  Směr rigid > shader > static je v tomto běhu konzistentní oběma
  směry ABBA, ale vzhledem k překrývání v původním běhu jde o směr
  jednoho PC běhu, ne o těsný důkaz pořadí shader × rigid. Ne z mobilu.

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

Celkem 324 kombinací tvarů (108 × LOD 0/1/2). Skutečné pokrytí podle
kontrol (po opravném kole): příslušnost částí, rozpočty a úplnost
rozdělení – všech 324 v sondě i matici sady `view`; kontakt – sada
`view` všech 216 animovaných (LOD 0/1) při švizích −1/−0,5/0/0,5/1
(shader=referenční přepočet, rigid=podmeshe splitů), sonda týchž 216
při 9 švizích; parita shader × rigid – každý plnovážný vrchol nohou
v LOD 0/1 všech oděvů, počet porovnání asertovaný proti očekávanému
počtu skutečně přítomných vrcholů (nemůže projít prázdně);
barevné varianty – všechny barvy `TRAIN_COLORS` v prostém oděvu
LOD 0 a v zimním i vánočním oděvu LOD 1; determinismus – jen auditní
sonda, všechny LOD 0/1/2 (matice sady determinismus znovu nekontroluje).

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

## Opravné kolo po nezávislém review (Codex Sol)

Produkční chování se nemění (žádná změna produkčního kódu, proto se
plný profil znovu nespouští; běží jen sada `view`).

- **Měření:** nástroj `--measure-vi-b` nově zaznamenává per vzorek
  držitele slotů, efektivní techniku a počty LOD 0/1; opakovaný ABBA
  běh a všech šest segmentů viz etapa E. Surový log:
  `C:\Users\drad\AppData\Local\Temp\vlacky-vi-b-people\measure-vi-b.log`.
- **Kontakt rigid:** kontrola kontaktu v sadě i sondě nově počítá
  minimum z podmeshů `split_rigid_mesh` po produkčních transformacích
  pivotů; shader zůstavá referenční přepočet s přesnou formulací
  rozsahu (viz etapa A). Reverzně ověřeno dočasným přesměrováním
  trojúhelníků jedné nohy do těla přímo ve splitu: matice hlásí
  `contact=false` ve všech kombinacích (prosté prohození obou nohou
  kontakt nemění – globální minimum je vůči záměně nohou symetrické,
  což bylo zvlášť ověřeno a souvisí jen se znaménky pivotů, ne
  s přiřazením trojúhelníků).
- **Rozsah testů:** parita rozšířena na LOD 1 a všechny oděvy s asercí
  počtu porovnání; barvy rozšířeny o zimní/vánoční LOD 1; determinismus
  sondy i pro LOD 2; souhrnná tabulka výše uvádí pokrytí každé kontroly.
- **Průniky:** `--vi-b-pierce` dosnímáno v obou extrémech a fázích
  0,25/0,75 pro 13 párů vč. vzhledu 17 a podzimních oděvů 3 (520
  snímků); v zachycených pózách není viditelný průnik, závěr je na ně
  omezený výše.

## Předávací záznam pro integračního agenta (schváleno uživatelem 2026-12-12)

Uživatel schválil výtvarné i technické výsledky VI-B na `3f0a6cb` pro společnou
experimentální integraci. Rozhodnutí: vertex shader zůstává hlavní technikou, pevné
části kompatibilním fallbackem (bez pohyblivých rukou), profil `cubic`, krok 0,35 m,
LOD 2 statický, stíny nohou zapnuté, animace ve výchozím stavu `off`. Žádný merge ani
rebase se v rámci VI-B neprovedl.

### Základ a finální commit

- Větev `experiment/character-art-vi-b-people` (origin), vychází z `683ed67`
  (VI-A4; `bd9fd61` je jeho předek). **Finální kódová revize `3f0a6cb`**; pozdější
  commit(y) na větvi mění jen tento dokument.
- Známý integrační základ: `experiment/character-art-vi-animation` @ `0ee8fc9`
  (VI-A5: konfigurovatelný limit 0/8/16/32, opravená 3D sonda). Společný předek
  s VI-B je `683ed67`.

### Změněné produkční soubory (`scripts/`, vůči `683ed67`)

Jen tři, a jen odstranění pilotní brány pevných částí:

- `scripts/view3d/person_walk.gd` – smazáno `rigid_pilot_ok`.
- `scripts/view3d/world_view.gd` – smazáno `_rigid_pilot_ok`, obě jeho použití
  (počítadlo `walked_this_sync`, kandidáti slotů v `_refresh_walk_slots`).
- `scripts/view3d/model_lod.gd` – jen komentář u `still_character`.

Dále testy `tests/character_lod_checks.gd` (matice VI-B, cache churn, živé kontroly),
nástroje `tools/character_walk_capture.gd`, `tools/vi_b_audit.gd` a tento dokument.
Beze změny: simulace, DTO, ukládání (`world_store.VERSION`), 2D pohup, výchozí
konfigurace, geometrie a rozpočty.

### Předpokládané konflikty s VI-A5 (`0ee8fc9`)

Zkušební sloučení v paměti (`git merge-tree`, bez zásahu do repozitáře) proběhlo
**textově bez konfliktů**, i když oba přístupy mění tytéž čtyři soubory
(`person_walk.gd`, `world_view.gd`, `model_lod.gd`, `tests/character_lod_checks.gd`).
Sémanticky ale zbývá:

1. **Přejmenování konstanty:** VI-A5 přejmenoval `PersonWalk.MAX_ANIMATED` na
   `MAX_ANIMATED_LIMIT` (+ `ANIMATED_LIMIT_STEPS`, `normalize_animated_limit`,
   `WorldView._walk_animated_limit()`, `RenderOptions.person_walk_max_animated`).
   VI-B testy a komentáře používají starý název. Po zkušebním sloučení zůstal **jeden
   zbylý odkaz `PersonWalk.MAX_ANIMATED` v `tests/character_lod_checks.gd:4720`**
   (v testu by způsobil chybu parsování celé sady `view`); je nutné zkontrolovat i
   zbylé komentáře a testy VI-B, které by měly číst efektivní limit
   (`_walk_animated_limit()`), ne pevných 32 – zejména kontroly s `slot_count() ==`
   a churnem 32 figur (VI-B testy je předpokládají při výchozím limitu 32).
2. **Pilotní brána:** VI-A5 ji ještě obsahuje (`rigid_pilot_ok` v `person_walk.gd`,
   `world_view.gd` ve dvou místech, test kolem `tests/character_lod_checks.gd:2384`).
   Při sloučení musí zvítězit smazání z VI-B (včetně starého testu brány); ručně ověřit,
   že žádný odkaz nezůstal (`git grep rigid_pilot_ok`).
3. `work/character-art-vi-b-plan.md` (z VI-A5) je původní návrh se seznamem „ověřeným
   místo odstranění brány“ a odhadem +2 draw calls na animovanou postavu; skutečný
   výsledek VI-B je v tomto dokumentu (brána odstraněna, protože označení částí je
   univerzální; změřeno +320 draw calls celé scény pro 32 figur, tj. přibližně +10
   na figuru – rozdíl proti odhadu +2 nebyl zkoumán).
4. Limit 0 (VI-A5) vypne animaci jako `off`; VI-B nový kód limit nečte, takže zde
   žádný další konflikt nevzniká.

### Společný animační rozpočet človíčků a zvířátek (VI-C)

- Limit 32 (UBO GLES3, 16 slotů na instanci s `instance uniform`) je **společný pro
  všechny instance se walk materiálem**, ne zvlášť pro človíčky. Zvířátka s týmž
  mechanismem ho musí sdílet s človíčky z jednoho rozpočtu (jedna volba slotů nebo
  jasně rozdělené kvóty součtem ≤ 32); jinak na mobilu přeteče UBO.
- Pevné části zvířátek vyžadují vlastní označení částí ve zdroji geometrie
  (společný `ShapeSink` je dnes v `person_model.gd`) – samostatné společné rozšíření,
  v VI-B neřešeno.
- Odvozená cache pevných částí (`RIGID_CACHE_LIMIT` 64, FIFO s připnutím živých)
  by měla zůstat jedna společná pro oba druhy, jinak se limit 64 násobí.
- Případný společný rozpočet je nutné odvodit z měření na zařízení (viz „nové měření
  G73“ v poznámce VI-A5), ne z čísel VI-B (PC).

### Otevřená rizika cache

- Pevné části nově platí pro všech 18 vzhledů × oděvy × barvy. Limit 64 odvozených
  zdrojů stačí pro 32 připnutých držitelů (nejvýš 32 připnuto), ale **cena přestaveb při
  změně slotu, LOD nebo oděvu na slabém mobilu není změřena**; PC churn (100 variant)
  jen potvrzuje omezený růst (≤ 64 položek).
- Rigid 32 zdrojů = 548 900 B odvozené cache; cache osob 6,23 / 6,97 / 7,52 MB
  (static / shader / rigid) na PC.
- Se sníženým limitem (8/16) a s trimem držitelů z VI-A5 je nutné znovu ověřit
  uvolňování odložených zdrojů a „falešnou připravenost“ po vyřazení z FIFO/LRU; VI-B
  to ověřilo jen při limitu 32.

### Co je nutné ověřit při integraci (neověřeno v VI-B)

- **Nastupování, dosednutí a přeprava človíčků ve vozidlech.** Sedící/nastupující
  postava nechodí už z návrhu DTO (`walking` jen při skutečné chůzi po trase), ale
  VI-B to zvlášť neotestovalo; ověřit přechod chůze→nastupování→sedění→vystupování
  u pevných částí i shaderu (uvolnění držitele, pivoty, skrytí v pohledu z očí).
- **Skutečný GLSL na mobilních zařízeních.** VI-B běžel jen na PC. Shader je ověřen
  na A7 v VI-A/A7; po rozšíření na 18 vzhledů ho nikdo na zařízení nespouštěl. G73
  (PowerVR) jede přes pevné části – nové měření G73 je podle poznámky VI-A5 při
  společné integraci nutné. Test kontaktu u shaderu je jen CPU přepočet referenční
  deformace (nedokazuje GLSL znaménka ani posun pivotu).
- **Vizuální rozdíl standardního a animačního materiálu při rozběhu a zastavení.**
  Ruční shader není bitově shodný se standardním materiálem. V klidové póze se liší
  v průměru v 3,0 % pixelů snímku, nejhorší buňka 6,2 % (bílý pásek vánoční čepice,
  zadní pohled), maximální rozdíl 115/255. Při rozběhu (výměna materiálu) a
  zastavení (návrat) může proto nastat drobná změna odstínu; u pevných částí je klid
  přesný. Uživatel výsledek schválil, na zařízení nepřeměřeno.
- Hřiště, mola, mosty, Zpět/Znovu, uložení/načtení a reset světa kryjí stávající
  sady z VI-A beze změny; VI-B je nerozšiřoval.

### Stav automatických testů a review

- Sada `view` po opravném kole (`3f0a6cb`): PASS, 5547 kontrol. Nové kontroly jsou
  reverzně ověřeny (s vrácenou branou a s odstraněným označením nohou padají).
- **`Full` proběhl na `eaf252e` (10777 kontrol, 0 selhání), nikoli na posledním
  commitu `3f0a6cb`.** Opravné kolo mezi nimi mění jen testy, nástroje a dokumentaci
  (`git diff eaf252e 3f0a6cb -- scripts` je prázdný). Finální společný `Full` se provede
  při integraci.
- Nezávislé review (Codex Sol 6.2 Medium, jen čtení) proběhlo nad `eaf252e`: 0 × P1,
  2 × P2, 2 × P3 (průkaznost měření a testů, ne produkční kód); opraveno v `3f0a6cb`.
  Opravné kolo už znovu reviewováno nebylo (na pokyn uživatele se review neopakuje).
- Měření na PC (A/B/B/A, 32 figur): rigid > shader > static v P50 snímku i `view.sync`;
  pořadí shader × rigid je směr jednoho běhu (v prvním běhu se P50 snímku lišilo jen o
  0,01 ms). Podrobně výše v etapě E. Mobil neměřen.
- Média, tabule a surové logy: `C:\Users\drad\AppData\Local\Temp\vlacky-vi-b-people\`
  (nemazat).
