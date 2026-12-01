# Lodička – samostatná plavba

První hratelná etapa z [návrhu lodiček](boats-concept.md) a [výtvarného prototypu](boats-model-proposal.md): jedna plachetnice, kterou dítě položí na jezírko a pozoruje. Zatím bez mol a bez cestujících.

## Co je hotové

- **Položení a přenos.** Nástroj *Loďka* ve Stavbách. Ťuknutí na jezero loďku položí, na souš nebo blíž než půl trupu ke břehu ne. Rukou ji lze zvednout a přenést na jiné jezero; spadlá na souš nebo na břeh se vrátí na poslední platné místo.
- **Dva režimy.** *Čekání* (kotva) a *volná plavba* (vlnky). Krátké ťuknutí je střídá, tažení zvedá. Ťuknutí se pozná až při puštění podle stejného prahu jako ostatní hračky.
- **Plavba.** Loďka si vybírá bezpečné cíle uvnitř dosažitelné části jezera, plynule zatáčí (max. 0,8 rad/s), zrychluje a brzdí, u cíle zpomalí. Když není kam bezpečně plout, klidně zastaví.
- **Navigace** (`scripts/lake_navigation.gd`, čistá geometrie): obrys vody se zmenší o poloměr celého trupu, takže trup se do něj vejde v každém natočení. Vzniklé části oddělují úzká hrdla. Trasa je přímá, když na ni vidí; jinak se hledá v triangulaci části a zkrátí se stejnoprůhledovým testem. Grafy se staví až při potřebě a drží, dokud se jezero nezmění – ne každý snímek.
- **Brázda** podle skutečného zatáčení (poloměr = rychlost / úhlová rychlost, kvantovaný do čtyř oblouků), mizí při zastavení, na ledu, v LOD 2 a když by její konec vyšel na břeh nebo do mělčiny. Varianty jsou omezené: 3 fáze × 9 poloměrů.
- **Zima.** Na ledu loďka stojí, nemá brázdu a má zimní model se sněhem na palubě. Po oblevě se zase rozpluje.
- **Ukládání a historie.** Verze světa 33; starší světy dostanou prázdný seznam. Ukládá se poloha, natočení, režim a vlastní semínko rozhodování. Položení, přenesení, smazání gumou i přepnutí režimu jsou jeden krok Zpět/Znovu; autonomní plavba historii neplní, jen průběžné ukládání.
- **2D a 3D** čtou stejnou simulaci: 2D kreslí `WorldState.boats` přímo, 3D dostává živé pózy přes `read_boats()`. Pohyb nikdy nevstupuje do podpisu statické scény, takže plavba nespouští přestavbu krajiny.

## Kde to je

| Soubor | Co dělá |
|---|---|
| `scripts/lake_navigation.gd` | bezpečná vodní plocha, části, viditelnost, trasa, náhodný cíl |
| `scripts/boat.gd` | hračka: stav, jízda, brázda, ukládání stavu |
| `scripts/boat_art.gd` | 2D podoba trupu, plachty a dvou značek režimu |
| `scripts/view3d/boat_models.gd` | převzatý schválený generátor (dřív `experiments/view3d/boats_models.gd`) |
| `scripts/view3d/world_view.gd` | `_sync_boats`: sdílené meshe, LOD, houpání, brázda |
| `scripts/main.gd` | nástroj, položení, tažení, ťuknutí, guma, koš |
| `scripts/world_store.gd`, `scripts/history_state.gd` | uložení a Zpět/Znovu |
| `tests/boat_checks.gd`, `tests/boat_view_checks.gd` | regresní kontroly 2D a 3D |

## Opravy po nezávislém review

Sol potvrdil dva P1 a několik P2/P3 nálezů; architekturu schválil. Závěrečné review našlo další tři reprodukované chyby (P1 + 2× P2), jejich opravy a regrese jsou v tabulce níže.

| Nález | Oprava | Ověřuje |
|---|---|---|
| **P1** příď přes 2D břeh (3D obrys je u vnitřních rohů větší) | Společná bezpečná plocha je **průnik** obou obrysů: `LakeNavigation.build(shore, r, rounded)` zmenší obojí o poloměr trupu a protne. Používá ji položení, přenos, volba cíle i jízda (`Main.boat_water`, sdílená cache podle `Streams.revision`). | `_shore_safety` v `tests/boat_checks.gd`: mřížka míst a čtyř natočení v U jezeře, celý otočený trup musí ležet v 2D pobřeží; totéž při 160 krocích plavby. |
| **P1** načtení zahodí rozjetou plavbu | `capture_state()` ukládá cíl, zbytek trasy, index bodu, rychlost a **přesný `rng.state`** jako řetězec; `restore_state` je vrací a trasu k témuž cíli jen znovu sestaví, bez nového losu. Stejný slovník používá ukládání i historie. | `_continues`: dva běhy po 60 krocích, jeden s uložením a načtením přes JSON ve 26. kroku; odchylka ≤ 0,05 jednotky. `_saving` ověřuje i shodu `rng.state`. |
| **P2** trasa/ krok mimo bezpečnou plochu | `can_see` je přesný test: oba konce uvnitř a **žádná hrana polygonu** nesmí protnout úsek. `path()` ověří každý výsledný úsek a jinak vrátí prázdno (loďka zastaví). `_advance` kontroluje celý krok, ne jen jeho konec. | `_sailing` (úseky), `_concave`, `_shore_safety`; test „whole step“ v `_sailing`. |
| **P2** plavba po vymazání vody, zastaralá brázda při pauze | `Streams.revision` se zvedá v `refresh()`; loďka ji sleduje a při ztrátě vody **okamžitě** vynuluje rychlost, zruší cíl i trasu a schová brázdu. Vodu a sezónu čte i při pauze (`_refresh_water` před návratem). | `_erased_water`: guma bez `notify_edited`, loďka se po jednom kroku zastaví a ani při pěti dalších podrženích neujede; `_winter` ověřuje pauzu přes sezónu. |
| **P2** zahnutá brázda na souš | Místo tří sond se kontroluje **celý obal vykreslené brázdy** (`BoatModels.WAKE_BOUNDS`, 4×3 body po otočení) proti hluboké vodě. | `_waits` a běžná plavba: brázda se nikdy neobjeví mimo hlubokou vodu; `_wake_bounds` v `_sailing`. |
| **P2** hledání cíle každý snímek, drahé přepočty při tažení | Po neúspěchu čeká 2 s (`RETRY_DELAY`), RNG se nečerpá; změna vody čekání zruší. Navigace je sdílená a invaliduje se jen podle `Streams.revision`, ne podle každé editace světa. | `_waits`: `rng.state` se během čekání nemění. |
| **P2** dvě loďky na jednom jezeře | Na jezero jen jedna autonomní loďka: položení i přenos na obsazené jezero se odmítne, trupy se nesmějí překrýt. Při načtení/undu zůstanou navíc loďky jako hračky (`autonomous = false`, režim čekání); nikdy se nemažou. | `_one_per_lake`. |
| **P2** přenos rozjeté loďky na jiné jezero nechal starou vodu a trasu | `Boat.teleport(point)` při platném položení vynuluje rychlost, cíl, trasu i brázdu a zneplatní `_water_revision`; další snímek vyhodnotí jezero pod novým místem. | `_carrying_far`: plavba na jezeře A, přenos na B, prázdná trasa, `nav.shore == B`, 90 kroků v bezpečné vodě B; návrat na A; přenos mezi dvěma oddělenými částmi jednoho jezera. |
| **P1** opačná orientace jezera | Vstupy do `LakeNavigation.build()` se normalizují na kladnou orientaci; výsledky `offset_polygon()` a `intersect_polygons()` procházejí `filled()`, které třídí vnější plochy a díry podle orientace. | `_orientation`: stejný obdélník i konkávní jezero oběma směry, stejná plocha, položení a plavba; `Full`. |
| **P2** zakřivená brázda na souš | `BoatModels.wake()` ukládá konvexní obal skutečného meshe pro každou variantu fáze/ohybu. `Boat._wake_on_water()` transformuje obal a ověří vrcholy i hrany proti hranicím hluboké vody; při nejistotě brázdu skryje. | `_wake_geometry`: reprodukce (břeh y=40, loď 230,88, ohyb 2.2), 45 kombinací fáze/ohybu/vzdálenosti, skutečné vrcholy a hrany; GL render. |
| **P2** změna fáze po kontrole | `_wake_tick()` nejdřív určí kandidátní `next_phase`, ověří přesně dvojici `(next_phase, wake_bend)` a teprve pak nastaví `wake_phase`; nebezpečná fáze zůstane skrytá. | `_wake_phase`: přechod 0 → 2 u břehu (čtyři vrcholy nové fáze na souši) a všechny přechody mezi fázemi u břehu i na otevřené vodě. |
| **P2** ztracená prodleva po načtení | `capture_state`/`restore_state` ukládají `retry_in`; první obnovení stejné vody prodlevu zachová, skutečná změna vody ji zruší. | `_retry_state`: malé jezero 160×130, JSON i Zpět/Znovu, shoda `_retry_in`, `_rng.state` a dalších cílů. |
| **P3** náhled tažení odmítal vlastní loďku | `_update_boat_drag` předává `_dragged_boat` jako `ignore` do `_boat_placement`, takže loďka nepočítá sama sebe jako obsazené jezero ani překryv. | `_carrying_far` kontroluje barvu náhledu před puštěním; se vrácenou opravou padá. |
| **P3** Escape nezruší tažení | Lodní gesta přidána do stejné podmínky jako auta. | `_cancel_interaction` (společný test `world_input`). |

Zbývá jen kosmetika: 3D nemá značku režimu a 2D nemá brázdu. Stav je společný (`sailing()`), takže se oba pohledy nerozcházejí; doplnění je v `PLAN.md`.



- Po opravě fáze brázdy: samostatná lodní sada **177/0**, `Play` **1921/0**. `Full` **3335/0** byl na předchozím HEAD `0c99f56`; po změně pořadí fáze se podle zadání neopakoval. Dřívější `Full` měl 3252/0.
- Před opravou fáze padaly 4 nové kontroly přechodu 0 → 2; po opravě procházejí.
- Skutečné rendery: `%TEMP%\vlacky-boats-game` – 2D léto a zima, 3D zblízka s brázdou, 3D široký, zima, večer. Schválený model, spáry v LOD 0, zimní sníh i brázda vypadají jako v galerii.
- Oprava brázdy závěrečného review: skutečný GL render z tabletu je v `%TEMP%\vlacky-tablet-3d-3384625493fb4b99bec4103eb88564c7\` (`wide.png`, `chase.png`); brázda je na vodě, ne na břehu.
- Navigace: kruhové jezero, zátoka za mysem (trasa se ohne), hrdlo, které bezpečnou vodu rozdělí na dvě části, a kapsa bez místa na trasu (loďka zastaví).

## Měření na Galaxy Tab A7

### Metodika

- Samsung Galaxy Tab A7 (SM-T500), Android, benchmark `cz.vlacky.hra.benchmark`, **cílová konfigurace `gl_compatibility` / OpenGL ES** (ověřeno v `VIEW3D_META`), obraz 1280 × 768 (tablet 2000 × 1200).
- Nový profil `gameplay_boat_live` používá **skutečnou herní simulaci**: `Boat` v `world_state.boats`, 3D ji čte přes `WorldView.read_boats()`. Nejde o izolovaný rig prototypu.
- Stejný svět, jezero, kamera a délka pro všechny případy: 2 s pauza (warmup), 0,5 s nepa­uzovaný předstup, 12 s měření. Případy jdou za sebou `ref` → `sail_nowake` → `sail_wake` → `ref_repeat`.
- Dřívější dva běhy `regular` a jeden `stress` v tomto dokumentu byly také GL: build bez `-RenderingMethod` se řídil `project.godot`, který má `gl_compatibility`. Níže je navíc **explicitní GL běh** a samostatné **Mobile/Vulkan** běhy pro platné srovnání rendererů.
- `regular` má 3 vlaky a 10 aut, `stress` 5 vlaků a 32 aut. V každém případě se kontroluje skutečně ujetá vzdálenost vlaků i aut (> 1 jednotka). Loďka ujela 226,4–226,9 mapové jednotky, brázda se kreslila 261–262 snímků.
- `-KeepInstalled`; benchmark zůstal nainstalovaný, běžná hra ani uložený svět se neměnily. Teplota tabletu 21,5–26 °C, USB napájení; explicitní GL/Vulkan běhy startovaly na 100 %, dřívější GL běhy na 58–60 %.
- Naměřené JSONy jsou v `%TEMP%\vlacky-boats-a7\`: `gl-regular-results.json`, `gl-stress-results.json`, `vk-regular-results.json`, `vk-stress-results.json`; starší GL běhy jsou tam jako `regular-a-results.json`, `regular-b-results.json`, `stress-results.json`.

### Klidný svět `regular` (dva běhy, GL)

| Varianta | Průměr (ms) | P95 (ms) | Max (ms) | Draw calls | Primitives | Video (MB) |
|---|---:|---:|---:|---:|---:|---:|
| Reference bez loďky | 26,40 (26,27–26,52) | 32,86 (32,62–33,09) | 38,84 / 70,14 | 155,32 | 120 562 | 111,67 |
| Loďka, brázda skrytá | 25,86 (25,82–25,90) | 30,96 (30,93–30,99) | 39,52 / 39,96 | 156,18 | 120 689 | 111,72 |
| Loďka s brázdou | 25,46 (25,44–25,47) | 32,33 (31,86–32,79) | 37,26 / 41,09 | 156,83 | 120 729 | 111,72 |
| Opakovaná reference | 24,74 (24,72–24,76) | 30,69 (30,62–30,75) | 35,76 / 36,17 | 155,17 | 120 552 | 111,67 |

- Proti průměru obou referencí (25,57 ms, P95 31,77 ms, 155,25 draw calls, 120 557 primitives, 111,67 MB):
  - **loďka bez brázdy:** +0,29 ms průměru, −0,81 ms P95, +0,93 draw callu, +131 primitives, +49 020 B video paměti;
  - **loďka s brázdou:** −0,11 ms průměru, +0,56 ms P95, +1,58 draw callu, +171 primitives, +49 020 B video paměti.
- Reference sama kolísá mezi běhy o 1,5 ms průměru a 0,5 ms P95; loďka i brázda jsou uvnitř tohoto rozptylu. Jeden 70ms snímek v první referenci běhu A se v běhu B neopakoval (max 38,84 ms).
- Cíl **P95 ≤ 40 ms** je splněný ve všech případech; nejvyšší P95 má první reference 33,09 ms, loďka s brázdou 32,79 ms.

### Explicitní cílová konfigurace GL

Build s `-RenderingMethod gl_compatibility` hlásí v `VIEW3D_META` **`gl_compatibility/OpenGL ES`**, Adreno 610, 1280 × 768. Zopakoval stejné hodnoty:

| Varianta | Průměr (ms) | P95 (ms) | Max (ms) | Draw calls | Primitives |
|---|---:|---:|---:|---:|---:|
| Reference bez loďky | 26,56 | 33,17 | 65,54 | 155,26 | 120 560 |
| Loďka, brázda skrytá | 25,89 | 30,83 | 41,10 | 156,20 | 120 688 |
| Loďka s brázdou | 25,49 | 31,75 | 36,54 | 156,86 | 120 732 |
| Opakovaná reference | 24,78 | 30,73 | 38,42 | 155,16 | 120 551 |

Explicitní GL běh se od dřívějších GL běhů liší do 0,2 ms průměru a 0,3 ms P95, takže tabulka výše i závěr o cílovém rendereru platí.

### Zátěžový svět `stress` (GL)

| Varianta | Průměr (ms) | P95 (ms) | Max (ms) | Draw calls | Primitives | Video (MB) |
|---|---:|---:|---:|---:|---:|---:|
| Reference bez loďky | 29,16 | 35,64 | 45,81 / 48,81 | 165,29 | 122 993 | 112,60 |
| Loďka, brázda skrytá | 29,84 | 36,96 | 46,74 | 166,25 | 123 136 | 112,65 |
| Loďka s brázdou | 29,93 | 36,31 | 46,61 | 166,85 | 123 165 | 112,65 |
| Opakovaná reference | 28,92 | 35,63 | 48,81 | 165,22 | 122 993 | 112,60 |

- Proti průměru referencí (29,16 ms, P95 35,64 ms): loďka bez brázdy +0,68 ms / +1,32 ms, s brázdou +0,77 ms / +0,67 ms; draw calls +1,0 / +1,6, primitives +143 / +172, video paměti +49 020 B.
- **P95 zůstává pod 40 ms** i v zátěži (36,96 ms). Maxima 44–50 ms jsou ojedinělé delší snímky, ne P95 (ref 48,81 ms v dřívějším běhu, 50,18 ms v explicitním GL běhu).
- Doprava se skutečně hýbala: auta ujela 22 400–22 500 mapových jednotek, vlaky 2 690–2 698 za 12 s.
- Explicitní GL `stress` (stejný build s `-RenderingMethod gl_compatibility`) dal ref 29,32 / 35,73, bez brázdy 29,80 / 36,19, s brázdou 29,74 / 35,98 a ref znovu 29,01 / 35,47 ms; draw calls 165,1 / 166,3 / 166,8 / 165,3, primitives 122 989 / 123 138 / 123 172 / 122 988. Shodné s tabulkou v rámci šumu.

### Srovnání s Mobile/Vulkan

Build s `-RenderingMethod mobile` hlásí v `VIEW3D_META` **`mobile/Vulkan 1.1.128`**, stejný Adreno 610, 1280 × 768, stejný profil a stejné případy. Na A7 je výrazně pomalejší:

| Scénář | Průměr (ms) | P95 (ms) | Max (ms) | Draw calls | Primitives | GPU (ms) | Main (ms) |
|---|---:|---:|---:|---:|---:|---:|---:|
| Vulkan regular – ref | 34,33 | **45,97** | 56,23 | 155,58 | 120 567 | 24,23 | 18,53 |
| Vulkan regular – bez brázdy | 34,01 | **45,51** | 58,03 | 156,47 | 120 711 | 22,95 | 19,08 |
| Vulkan regular – s brázdou | 33,81 | **45,48** | 58,97 | 157,12 | 120 750 | 22,77 | 18,92 |
| Vulkan regular – ref znovu | 32,64 | **43,78** | 52,36 | 155,34 | 120 585 | 21,96 | 17,64 |
| Vulkan stress – ref | 34,25 | **43,81** | 57,82 | 165,70 | 122 885 | 24,41 | 26,18 |
| Vulkan stress – bez brázdy | 34,14 | **41,81** | 47,68 | 166,53 | 123 069 | 23,12 | 26,73 |
| Vulkan stress – s brázdou | 34,42 | **42,99** | 50,58 | 167,17 | 123 108 | 23,35 | 26,99 |
| Vulkan stress – ref znovu | 33,36 | **41,28** | 45,08 | 165,72 | 122 922 | 22,18 | 25,95 |

- Vulkan **nesplňuje cíl P95 ≤ 40 ms** ani v klidném světě (43,78–45,97 ms), ani v zátěži (41,28–43,81 ms).
- Proti referenci je loďka i tady levná: regular +0,32/+0,52 ms průměru a +0,60/+0,64 ms P95, stress +0,34/+0,62 ms a −0,73/+0,45 ms; draw calls +0,8 až +1,7, primitives +135 až +204. Problém je základ Vulkanu, ne loďka.
- Vulkan je proti GL pomalejší o **+7,1 ms průměru a +12,0 ms P95** v klidném světě (ref 33,49/44,88 vs 26,40/32,86) a o **+4,6/+6,9 ms** v zátěži (ref 33,80/42,55 vs 29,16/35,64). U loďky s brázdou je rozdíl podobný (+8,35/+13,15 ms regular).
- `gpu_ms` je ve Vulkanu 22–24 ms, takže snímek je GPU-bound; v GL ovladač GPU čas nepředává (`gpu_ms = 0`) a snímek je omezený hlavně aktualizací a čekáním. Video paměť Vulkanu je 81,6–82,6 MB proti 111,7 MB v GL; jde o jiné účtování, ne o výhodu.
- Vulkan `regular`: render fáze 14,2–15,1 ms, main 17,6–19,1 ms, CPU viewportu 0,98–7,15 ms (první ref 7,15, další případy ~1,0). Vulkan `stress`: render 6,8–7,5 ms, main 26,0–27,0 ms, CPU viewportu 0,81–6,87 ms.
- Závěr: **cílový `gl_compatibility` je na A7 v pořádku, Mobile/Vulkan ne.** Vydání nepřepínat na Vulkan bez optimalizace; projekt zatím správně zůstává na GL.

### CPU, paměť a brázda

- **GL** `regular`: hlavní aktualizace 13,3–13,8 ms, render fáze 5,0–5,2 ms, CPU čas viewportu 2,56–2,61 ms, frame setup 0,08–0,09 ms.
- **GL** `stress`: hlavní aktualizace 22,5–23,5 ms, render fáze 4,2–4,4 ms, CPU čas viewportu 2,17–2,25 ms. Zbytek do průměru snímku je čekání na GPU/obnovovací frekvenci.
- V GL je `gpu_ms` 0: ovladač na A7 dobu GPU nepředává, takže GPU část nelze oddělit. Vulkan naopak hlásí 22–24 ms a je GPU-bound; podrobnosti jsou v tabulce výše.
- **GL** video paměť: reference 117 095 798 B, loďka 117 144 818 B v obou případech, tj. **+49 020 B (~48 KiB)**; brázda zvlášť nezměřitelná (stejná hodnota).
- **GL** PSS procesu (`dumpsys meminfo`) po případech běhu A: ref 307 962 kB, sail_nowake 316 868 kB, sail_wake 318 376 kB, ref_repeat 317 294 kB. Je to kumulativní stav procesu (cache, swap), ne izolovaný přírůstek loďky; grafická složka PSS se zvedla o ~2–2,5 MB a zůstala i v opakované referenci. Přímý důkaz je proto video paměť (+48 KiB).
- Brázda: `sail_wake` ji vykreslil 261–262 snímků z 262, `sail_nowake` 0. Během 12 s se stav brázdy přepnul 3× (regular i stress); nešlo o střídání po snímcích, ale o plánované skrytí u břehu nebo při zastavení. V zimě je brázda vypnutá, v LOD 2 se skrývá.

### Vizuální kontrola

Skutečné snímky z tabletu (2000 × 1200) jsou v `%TEMP%\vlacky-boats-a7\`: `2d.png`, `wide.png`, `close.png`, `chase.png`, `zoom.png`, `shore.png`, `winter.png`, `evening.png` a přehled `contact.png`.

- `2d.png`: loďka na jezeře, značka režimu a spodní lišta; kamera je vycentrovaná přes `_set_view_anchor`, ne přepsáním `Camera2D.position`.
- `wide.png`, `close.png`, `chase.png`, `zoom.png`: skutečný trup, plachta a brázda; chase sleduje loďku zpoza zádě, close je statický LOD 0, wide LOD 1, zoom projde 0 → 1 → 2 se čtyřmi změnami LOD.
- `shore.png`: loďka u břehu, celý trup na vodě, brázda správně chybí.
- `winter.png`: zamrzlé jezero, zimní model se sněhem, bez brázdy a bez pohybu.
- `evening.png`: večerní světlo, plavba a brázda 149/149 snímků.
- Vizuální P95 v GL (krátké 4s vzorky, ne hlavní měření): 2D 18,3; wide 32,1; close 27,5; chase 27,0; zoom 33,3; shore 37,0; winter 33,0; evening 34,8 ms. Vše pod 40 ms.
- Snímky se pořizují po pauze simulace; loďka se před pauzou zastaví ve procesu, aby jí zůstal poslední stav brázdy. Bez toho hra při pauze brázdu schová a snímek je bez ní.

Dřívější izolovaný prototyp na Moto G73 (PowerVR, OpenGL ES, 2000 × 900, profil `gameplay_boats`) měl referenci 29,73 ms / P95 35,75 ms a loďku s brázdou 30,00 ms / P95 36,13 ms; na telefonu už reference překračovala cíl 33,3 ms. Šlo jen o prezentaci modelu, ne o herní simulaci.

### Závěr pro cíl

- Cílový **`gl_compatibility` / OpenGL ES** na A7: P95 **30,62–33,17 ms** v `regular` a **35,47–36,96 ms** v `stress` (dřívější i explicitní GL běh); cíl **P95 ≤ 40 ms je splněný**.
- **Mobile/Vulkan** na A7: P95 **43,78–45,97 ms** v `regular` a **41,28–43,81 ms** v `stress`; cíl **nesplněný**. Loďka za to nemůže, její přírůstek je i ve Vulkanu do ~0,6 ms průměru a ~0,6 ms P95.
- Pro merge v cílovém rendereru je výkon **přijatelný**: loďka přidává ~1,6 draw callu, ~170 primitives a ~48 KiB video paměti, čas snímku zůstává uvnitř rozptylu reference. Podmínkou je zůstat u `gl_compatibility`; přechod na Mobile/Vulkan by nejdřív potřeboval vlastní optimalizaci.

## Co zůstává otevřené

- **Pohled nad zádí loďky** jako volitelný 3D pohled. Benchmark má diagnostickou kameru `BoatChase`, ale hra zatím společné přepínání kamer nemá.
- **Pohled očima cestujícího** – až s přepravou cestujících.
- **Mola, přeprava, chůze k molu** – další etapa podle návrhu.
- **Plavba po potoce** – potok je jiná geometrie (šířka, soutoky, mosty).
- **Mobile/Vulkan na A7** – v cílovém GL je P95 pod 40 ms, ale Vulkan je 41–46 ms. Pokud by se vydání měnilo na Vulkan, je potřeba nejdřív optimalizovat; teď to není cíl.
- **Moto G73 s integrovanou loďkou** – A7 je změřená, telefon zatím jen s izolovaným prototypem. Na A7 je P95 pod cílem; na telefonu bude potřeba ověřit stejný profil, protože jeho reference byla už předtím nad 33,3 ms.
- Souvislý zoom a brázda jsou ověřené čítači LOD/brázdy a osmi snímky, ne videosouborem. Pro detailnější vizuální review by pomohl `screenrecord` během zoomu.
- Dvě loďky se navzájem nevyhýbají; v této etapě se srážkami nepočítáme.
