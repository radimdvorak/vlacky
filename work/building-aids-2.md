# Stavební pomůcky II

Navazuje na první etapu stavebních pomůcek v `main` ([work/building-aids.md](building-aids.md)), vychází z revize `59f9e7f`. Cíl zůstává stejný: jednoduché, intuitivní stavění vhodné pro děti, malebná krajina, spojitý datový model světa a plná kompatibilita starších uložení i volného stavění.

Postup je rozdělen do čtyř samostatně ověřitelných a sloučitelných etap v pořadí **E → F → G → H**.

---

## Etapa E – Dodatečné chodníky u existujících silnic

### Cíl a ovládání

Hráč může kdykoli doplnit chodníky k již postavené silnici (celé nebo jen vybranému úseku, jedné či oběma stranám), aniž by ji musel bourat.

- **Ovládání bez nového tlačítka:** využívá současný nástroj **Silnice** (`Toolbar.Action.ROAD`) a stávající třístavové tlačítko **Chodník u silnice** (`sidewalk_mode`: `0` vypnuto, `1` jednostranný vpravo ve směru tahu, `2` oboustranný).
- **Proč to nekoliduje se stavěním silnic:** `roads.gd` už při tahu podél existující silnice tento úsek pouze „přejíždí“ (`riding` v `Roads.plan`) a žádnou duplicitní silnici nevytváří. Tažení po existující silnici se zapnutým `sidewalk_mode > 0` proto přirozeně doplní chybějící chodníky bez změny silnice.
  - V režimu `1` určuje směr tahu, na kterou stranu silnice chodník přibude (vpravo po směru tahu).
  - V režimu `2` se doplní obě strany; existující chodníky či ruční úpravy se neduplikují, přibudou jen chybějící úseky nebo chybějící strana.
  - Krátké ťuknutí na silnici nebo kolmá odbočka bez jízdy podél silnice chodníky podél staré silnice nevytvoří.
  - **Hybridní tah** (částečně podél existující silnice a poté odbočení či prodloužení jako nová silnice) naplánuje jak nové silniční kusy, tak chodníky k projeté i nové části v jednom společném plánu a jednom kroku Zpět/Znovu.

### Technický návrh

1. **Sdílený plán silnice a projetých úseků (`scripts/roads.gd`, `scripts/main.gd`):**
   - `Roads.plan_stroke(...)` (sdílený náhledem i dokončením tahu v `_road_plan`) vrátí kromě nových kusů `pieces` také pole projetých úseků existujících silnic `ridden` — každý záznam má `{"points": PackedVector2Array, "road": int, "start_offset": float, "end_offset": float}`.
   - Projekce tahu používá směrově sladěný dotaz na existující committed silnice (`absf(heading.dot(tangent)) >= 0.866` v koridoru `CORRIDOR`), aby při přímém průjezdu křižovatkou nevypadávaly vzorky kvůli kolmé silnici.
   - Geometrie projetého úseku se vždy vyřezává z **přesné osy existující silnice** (`network.curves[road]` / `paths[road]`) ve směru tahu, nikoli z roztřesené čáry prstu. Chodník tak přesně drží odsazení `OFFSET = 40` jednotek v rovinách, zatáčkách i na mostech přes potoky (`STREAM_OFFSET = 54`).
   - Při odbočení z jedné existující silnice na druhou v křižovatce se konce úseků dotáhnou k uzlu křižovatky, aby nevznikaly mezery a rohy se plynule napojily.
   - Krátké doteky bez skutečné jízdy podél silnice (pod minimální délkou chodníku) se nezařazují.
2. **Rozšíření `scripts/road_sidewalks.gd`:**
   - `RoadSidewalks.plan(world, pieces, mode)` přijímá jak nové kusy (`road = -1`), tak projeté existující úseky (`road >= 0` s `start_offset` / `end_offset`).
   - V `Context.blocked()` vlastní existující silnice `own_road` neblokuje vlastní chodník v lokálním okně podélného offsetu (`<= NEIGHBOUR_ARC`, se započtením uzavřených smyček), ale vzdálené rameno téže silnice (např. U-zatáčka, okruh) i všechny ostatní silnice nadále blokují při `ROAD_REACH`.
   - Na volné (protější) straně T-křižovatky, kde druhá silnice pouze končí na naší vlastní ose a míří od chodníku pryč (nejbližší bod na cizím segmentu leží na lokálním úseku vlastní osy a ve vzdálenosti `>= OFFSET - 2`), se chodník uměle nepřerušuje; na straně ústí odbočky naopak spolehlivě zastaví a napojí se zaobleným rohem.
   - Existující překážky (voda, koleje, domy, vchody, tunely, stanice, stávající chodníky) i limity sítě (`MAX_PATHS`, `MAX_POINTS`, limity lávek) fungují beze změny a beze vzniku duplicit.
3. **Živý náhled, potvrzení, výkon a historie (`scripts/main.gd`):**
   - Při čistě dodatečném tahu (`pieces.is_empty()` a `_roads.preview.is_empty()`) se nepřestavuje silniční síť ani cache mostů — náhled jen aktualizuje `_walkways.set_preview_paths(sidewalks, true)`.
   - Při neplatném hybridním tahu (`valid == false`) se náhled chodníků skryje a při puštění se nic neuloží.
   - Při čistě dodatečném puštění (`pieces.is_empty()` a `not sidewalks.is_empty()`) se vůbec nemění `_roads.paths`, `_roads.signs`, křižovatky ani stav vozidel (`_traffic.reconcile()` se nevolá); přibudou jen `_walkways.paths`, zavolá se `_walkways.refresh()` a zapíše se jeden krok Zpět/Znovu. Pokud nepřibyl žádný chodník, historie se nemění.
   - Zachovává kontrolu `_finish_deck_edit` pro případ nové lávky přes potok.

### Ověření Etapy E

- Regresní testy v `tests/building_test.gd` (přímá silnice, zatáčka, T/X křižovatka, most přes potok, jednostranný/oboustranný režim, doplnění chybějící strany a chybějícího úseku, ochrana ručních chodníků a domů/vchodů, hybridní tah po existující + nová silnice, neplatný hybridní tah, neměnnost silnic/značek/aut, shoda náhledu s výsledkem, Undo/Redo, zrušení, uložení).
- Rozšíření simulací (`Building`, `Play` / `Village`, `Story`) o operaci dodatečného doplnění chodníků po existující silnici s ověřením skutečně přidaných chodníků, funkční chůze postaviček a reprodukovatelnosti replaye.
- Vizuální screenshoty před/po (2D + herní 3D s LOD) a srovnání výkonu vypnuto vs. zapnuto na husté síti.

---

## Etapa F – Mřížka s úhly 45° (koncepce)

### Ovládání a ukládání

- Jediné cyklické tlačítko **Mřížka** (`Toolbar.Action.GRID_AID`) se třemi stavy:
  - `0` – vypnuto (volné stavění),
  - `1` – pravoúhlá mřížka (současné chování, směry po 90°),
  - `2` – mřížka s diagonálami (směry po 45°).
- **Ikony:** tři jasně odlišné ikony v jednotném stylu `toolbar.gd` (světlý i tmavý režim):
  - vypnuto: jemná čtvercová mřížka (nevybrané),
  - 90°: zvýrazněná pravoúhlá mřížka,
  - 45°: zvýrazněná mřížka s čitelným diagonálním křížením / šikmou osou.
- **Kompatibilita `graphics.cfg`:** starší `grid = true` se načte jako režim `1` (pravoúhlá), `grid = false` jako `0`; nové ukládání zapíše celočíselnou hodnotu (`0/1/2`) nebo zachová zpětně čitelný tvar bez poškození ostatních sekcí.

### Geometrie a stabilita tahu

- Základní rozteč zůstává `120` jednotek (pokud experiment s diagonálními bloky neodhalí zásadní problém s šířkou ulic nebo domů).
- Vizuální podklad mřížky ve 2D ukáže jemné pomocné linie (při oddálení řidší; v režimu 45° doplněné o velmi jemné úhlopříčky nebo orientační značky, aby nezahlcovaly mapu).
- **8 směrů v jednom tahu:** vodorovný, svislý a oba diagonální (`±45°`).
- **Ochrana proti nervóznímu přeskakování:**
  - Zachovat hysterézi na hranici buňky a rozlišit **záměrnou diagonálu** od náhodného šikmého posunu prstu (směrová hysteréze / práh odchylky od aktuálního směru + vyhodnocení poměru `|dx|` a `|dy|` v klouzavém okně kroku).
  - Při návratu prstu po posledním úseku jej zkrátit stejně čistě jako v pravoúhlém režimu.
  - Korektní napojení na existující silnice, chodníky a vchody má vždy přednost před mřížkou.
  - Ověřit plynulost přechodů 90° ↔ 45° v `Roads.shape()` i sjízdnost aut/autobusů.
- **Podporované nástroje:** silnice, lesní cesty, chodníky; dále prověřit natočení po 45° pro domy, zahrady, hřiště a lampy (při zapnuté 45° mřížce bez magnetu, i při kombinaci s Magnetem, automatickými chodníky a řadami lamp).

---

## Etapa G – Automatické přechody pro chodce (koncepce)

### Základní princip

Plně využít existující systém v `scripts/walkway_crossings.gd` a `scripts/walkways.gd` — žádný paralelní objekt ani změna formátu světa. Automatický přechod je běžná krátká pěší cesta (`_walkways.paths`) spojující protější chodníky (nebo pěší infrastrukturu) přes asfaltovou vozovku, ze které si hra sama odvodí zebru, pěší graf a brzdění aut/autobusů. Hráč ji může kdykoli ručně smazat a platí na ni Zpět/Znovu.

### Porovnání variant ovládání (k rozhodnutí před implementací UI)

| Varianta | Jak funguje | Výhody | Nevýhody / rizika |
| --- | --- | --- | --- |
| **1. Jednoduché ťuknutí na silnici (v nástroji Chodník)** | Při vybraném nástroji **Chodník** ťuknutí na vhodné místo silnice (mezi dvěma protějšími chodníky) vytvoří příčný spojovací chodník se zebrou; tažení dál kreslí běžný chodník. | Žádné nové tlačítko, plná kontrola hráče (přechod vznikne jen tam, kam ťukne), velmi objevitelné a rychlé pro dítě. | Nutné jasné odlišení krátkého ťuknutí od zahájení tahu chodníku a čitelný náhled/odezva při prstu; samo nevytvoří přechody při stavbě celé čtvrti. |
| **2. Kontextová volba / pomocné tlačítko u nástroje Chodník (nebo Silnice)** | Další slot v panelu pomůcek zapíná automatické doplňování přechodů (např. u křižovatek při stavbě silnice/chodníku). | Hráč má jasný přepínač zapnuto/vypnuto; umožňuje hromadné vytváření přechodů na křižovatkách. | Přidává čtvrté tlačítko do plovoucího panelu pomůcek (těsnější v malých oknech 568×320). |
| **3. Rozšíření tlačítka Chodník u silnice** | Přidání 4. stavu tlačítka `SIDEWALK_AID` (např. oboustranný + přechody). | Žádné nové tlačítko v liště. | Čtyři cyklické stavy na jedné malé ikoně jsou hůře čitelné pro dítě a neřeší přidání přechodu bez překreslování silnice. |
| **4. Kombinace (doporučení k posouzení): ťuknutí v Chodníku + volitelné přechody u křižovatek** | V nástroji Chodník ťuknutí na silnici mezi chodníky vloží jeden přechod (okamžitá ruční kontrola); samostatně posoudit, zda přidávat automatiku u křižovatek jako volitelnou pomůcku. | Pokrývá přesnou ruční volbu bez zahlcení UI; křižovatkovou automatiku lze přidat jen tehdy, pokud projde vizuálním návrhem panelu na malých displejích. | Před implementací UI připravit vizuální návrh (ukázky tlačítek a náhledu) ke schválení uživatelem. |

### Geometrie a bezpečnost

- Přechod vzniká jen tam, kde propojí skutečné chodníky / pěší cíle na obou stranách silnice a kde `WalkwayCrossings._zebra_ok(...)` povolí zebru:
  - mimo střed křižovatky (`ROAD_JUNCTION_CLEAR`),
  - s dostatečným odstupem od ostatních přechodů (`ROAD_CROSSING_GAP`, příp. vyšší odstup pro automatiku, aby nevznikaly shluky),
  - mimo lesní cesty, mosty a jejich rampy, tunely, železniční přejezdy, zastávky a ostré zatáčky,
  - žádné duplicity ani nové automatické železniční přechody.
- Pokud vhodné místo neexistuje, přechod se jednoduše nevytvoří a nikdy nezamítne stavbu samotné silnice či chodníku.

---

## Etapa H – Mřížka pro koleje (koncepce)

### Zásadní omezení a studium současné železnice

Železnice (`scripts/track.gd`, `scripts/track_connections.gd`, `scripts/main.gd`) má zásadně odlišná pravidla než silnice:
- Šířka lože je `2 × BED_HALF = 38` jednotek (`RAIL_GAP = 9`, `SLEEPER_HALF = 15`), stanice a depa potřebují vlastní boční odstup.
- Trať vzniká vyhlazením (`Track.finalize`: resample 14 px, 4 průchody `_smooth`, `Curve2D` s `bake_interval = 4`) a při napojování na volné konce nebo odbočky (`_connect_tracks`, `_start_branch`, `_finish_drawing_to_track`) používá `Track.blend_ends(...)` pro plynulé tečny.
- Ostré pravoúhlé zlomy jako u silničního `_grid_append` by vedly k příliš malým poloměrům, nepřirozenému zlomení vlakových souprav nebo selhání výhybek.

### Ovládání

- Zobrazit stávající tlačítko **Mřížka** (`Toolbar.Action.GRID_AID`, s podporou 90° i 45° z Etapy F) také pro nástroj **Koleje** (`Toolbar.Action.TRACK`).
- Volné stavění (stav `0`) zůstává 100 % beze změny; nepřidávat zvláštní železniční tlačítko, pokud experiment neprokáže nutnost.

### Geometrie pro první experiment

- **Dlouhé rovné úseky a plynulé oblouky:** mřížka určuje směr (po 90° / 45°) a polohu rovných ramen, ale rohy mezi rameny se **zaoblují velkým poloměrem** (čtvrtkruh / plynulý oblouk nebo dostatečně odsazený rohový oblouk splňující bezpečný poloměr pro dlouhé soupravy s vagony), nikdy pravoúhlý zlom.
- **Rozteč souběžných kolejí:** ověřit, zda základních `120` jednotek dobře funguje pro nádraží (dvojitá stanice / souběžné koleje se štěrkovým ložem šířky 38 px a nástupištěm), nebo zda je u souběžných kolejí vhodná pomocná půlrozteč (`60` jednotek) pro samotné kolejiště bez stanice mezi nimi.
- **Priorita napojení:** napojení na volné konce (`_snap_start`, `_snap_end`) i tvorba odbočky (`_branching`, `_snap_mid`) mají přednost před mřížkou; přechod z mřížkového ramene do existující nepravidelné koleje řeší plynulé tečnové navázání (`blend_ends`).
- **Rozsah prvního experimentu:** kvalitní rovné koleje, souběžné tratě, přehledné okruhy s plynulými zatáčkami a čisté napojování na existující koleje (výhybky, přejezdy, mosty, tunely, stanice a depa beze změny). Složité automatické zhlaví nádraží zůstává mimo tuto etapu.

---

## Společné požadavky, výkon a ověřování

- **Kompatibilita:** staré světy se načítají beze změny formátu, 2D i 3D sdílejí totožnou výslednou geometrii.
- **Výkon:** zohlednit Galaxy Tab A7 (P95 ≤ 40 ms) a Moto G73 (P95 ≤ 33,3 ms); při pohybu prstu se vyhýbat zbytečným globálním přepočtům (např. nepřestavovat silniční síť při čistě dodatečném doplňování chodníků). Měřit zapnuto vs. vypnuto a případné nové regrese opravit ihned, ostatní optimalizace evidovat v `PLAN.md`.
- **Ověřování každé etapy:** cílené regresní testy, rozšíření simulací (`Building`, `Play`/`Village`, `Story`) včetně self-testů a replaye, závěrečný profil `Full`, vizuální screenshoty 2D + 3D s herním LOD (světlý i tmavý režim u nového UI) a nezávislé code review před doporučením k mergi.
