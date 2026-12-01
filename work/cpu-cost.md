# CPU náročnost hlavní aktualizace — Galaxy Tab A7

**2026-11-20**, Godot 4.7.2, Compatibility/OpenGL ES, Samsung Galaxy Tab A7 (Adreno 610). Navazuje na [render-cost.md](render-cost.md): tam vyšlo, že svět `stress` je omezen CPU (hlavní aktualizace ≈ 32–33 ms z ≈ 39 ms snímku). Tady je rozpis té aktualizace. Data: `%TEMP%\cpu_*.json`, `final_*.json`, `ab_*.json` (mimo repozitář).

> Historické: profily `cpu_step` a `cpu_index` (krok provozu 1/20 s a indexy) byly po začlenění do `main` odstraněny z menu benchmarku.

## Verdikt

1. **Silniční provoz (`RoadTraffic.step()`) tvořil ≈ 64 % hlavní aktualizace ve `stress`** (21,9 z 34,3 ms ve 3D nadhledu). Vlaky přidávají ≈ 3,8 ms (11 %), `WorldView.sync()` ≈ 3,6 ms (10 %), čtení stavu ≈ 1,0 ms, nezměřený zbytek ≈ 4,6 ms (13 %).
2. **Hlavní prokázané úzké místo je počet průchodů `_advance`, ne jejich obsah.** Podkrok byl nejvýše 1/30 s, takže každý snímek delší než ≈ 33 ms dvakrát procházel všechna auta (64 volání místo 32) — právě když byla hra pomalá. Žádná z funkcí uvnitř provozu nebyla samostatně větší než ≈ 6 ms.
3. **Zásah: nejdelší krok pomalého snímku 1/30 → 1/20 s** (`RoadTraffic.SLOW_FRAME_STEP`). Snímek do 50 ms je teď jeden průchod. Na A7 ve `stress` klesl P95 z 46–50 na 33–38 ms (cíl 40 ms splněn s rezervou 2–7 ms), viz „Provedené experimenty“. Ve `regular` beze změny (tam už byl jeden průchod).
4. **Další dva experimenty z analýzy:** ohraničení rezervovaných odboček je přesné, ale ušetří < 1 ms (vráceno); „zóna přejezdů“ dala 0–1 ms (vráceno dříve).
5. **Druhé kolo (indexy místo prohledávání všeho):** přejezdy a bloky podle silnice, vedoucí auto podle hrany, levnější kandidáti a jedna mřížka na krok dávají na A7 ve `stress` −9 % CPU aktualizace (−1,9 až −2,8 ms) a P95 ≤ 36,4 ms se skutečnou pojistkou; ve `regular` −4 až −6 %. Přidání vzdáleného přejezdu už nezdražuje nesouvisející auta (0 % místo +23 %). Replay 160 kontrolních bodů je bitově shodný. Podrobnosti v kapitole „Druhé kolo“.

## Metoda

- **Sonda:** `scripts/cpu_probe.gd` — `begin(název)` / `end()` s mezipaměťovým zásobníkem, součty v paměti (bez logu při každém volání). Zásobník odečítá vnořené sondy od rodiče: *exclusive* se sčítá na změřený čas bez dvojího započtení, *inclusive* je celé volání. Příznak `enabled` je vypnutý, mimo benchmark platí jediný test příznaku. Hlášení probíhá po skončení měření ve více řádcích `BENCH_3D_CPU` (limit Androidu 1 024 bajtů na řádek); spouštěč je ukládá do `results.json` (`cpu`).
- **Profil `cpu_cost`** (`experiments/view3d/comparison.gd`, tlačítko „Změřit CPU podle systémů“, `-Profile cpu_cost`): světy `regular` i `stress`, pohledy 2D mapa, blízký nadhled a kabina vlaku, **pevné rozlišení 1280 × 768**, pojistka rozlišení vypnutá, realtime, 2 s zahřátí a 8 s měření, vozidla jedou (auta ≈ 14 600 j. ve `stress`, ≈ 4 700 ve `regular`; vlaky 3 300 / 1 800). Každý pohled se zapnutou a vypnutou sondou, dvakrát, v obráceném pořadí.
- **Sondy v kódu (zůstávají):** `RoadTraffic._process`/`step` (počet podkroků, `_advance`, stavba a indexace prostorové mřížky), `Train._process`, `WorldState.read_trains/read_vehicles/read_payloads/read_switches`, `WorldView.sync` (prostředí, vozidla, náklad, brány, depa, hřiště, zahrady, výhybky), řadič pohledu (`controller.process`, kamera, ModelLOD, sníh).
- **Dočasná jemná instrumentace (jen při měření, do repozitáře nejde):** `_leader`, `_try_pass`, `_cruise_speed`, `clear_pose`, `_clear_cars`, `_crossing_limit`, `_on_crossing`, `_crossing_obstacle`, `_turn_blocked`, `_maneuver_clear`, `_plan`, `_crossing_presence` (+ přepočet), `Train.car_locations`/`_locate_cars`, `RoadCar.pose`. Přidává ≈ 12 ms na snímek (≈ 11–13 µs na pár `begin`/`end`, 900–1 100 párů na snímek), proto jsem hodnoty **přepočetl**: režie jednoho páru = (aktualizace se sondou − bez sondy) / počet párů a odečtena u sondy, která ji způsobila. Součet přepočtených exkluzivních časů (31,8 ms) pak sedí na změřený čas bez sondy (35,3 ms), nezměřený zbytek ≈ 3,5 ms. Čísla jemných sond jsou proto **odhady ±10–15 %**, nikoli přesné hodnoty.
- **Režie hrubých sond (zůstávají v kódu):** vypnuté: jediný test příznaku na ≈ 150 voláních za snímek, v šumu měření (±1 ms); zapnuté: +0,3 až +2,7 ms na snímek (`final_*.json`), tedy ≤ 8 % aktualizace.

## Rozpis CPU podle systému (hrubé sondy, A7, ms na snímek)

### `stress` (32 aut, 5 vlaků)

| Systém | Nadhled | Kabina | Mapa 2D |
|---|---|---|---|
| **`RoadTraffic._process` celkem (inclusive)** | **24,1** | **22,3** | **24,0** |
| z toho `_advance` (64× na snímek, ≈ 300–340 µs/auto) | 21,9 | 20,2 | 21,8 |
| z toho stavba a indexace mřížky | 0,7 | 0,6 | 0,8 |
| **`Train._process` (5 vlaků)** | 3,8 | 3,8 | 3,8 |
| `WorldView.sync()` celkem | 3,6 | 3,6 | – |
| z toho vlastní tělo (pozice vozidel) | 1,65 | 1,7 | – |
| z toho náklad (`_sync_payloads`) | 0,8 | 0,8 | – |
| z toho brány | 0,3 | 0,3 | – |
| čtení stavu (`read_trains`+`read_vehicles`+`read_payloads`) | 1,0 | 1,6 | – |
| kamera a řadič (ModelLOD, sníh) | 0,1 | 0,9 | – |
| **změřeno celkem (přepočteno)** | **29,7** | **29,2** | **24,7** |
| **nezměřený zbytek** | **4,6** | **5,0** | **3,3** |
| **hlavní aktualizace bez sondy** | **34,3** | **34,2** | **28,0** |
| podkroků na snímek | 1,99 | 1,79 | 1,99 |
| průměr / P95 snímku bez sondy | 41,3 / 48,4 | 40,9 / 49,7 | 36,3 / 45,6 |

### `regular` (10 aut, 3 vlaky)

| Systém | Nadhled | Kabina | Mapa 2D |
|---|---|---|---|
| `RoadTraffic._process` (inclusive) | 5,0 | 6,8 | 6,5 |
| `Train._process` | 2,0 | 1,5 | 1,5 |
| `WorldView.sync()` | 3,1 | 2,4 | – |
| čtení stavu | 0,7 | 1,2 | – |
| nezměřený zbytek | 5,4 | 3,5 | 3,4 |
| hlavní aktualizace bez sondy | 15,4 | 14,2 | 10,7 |
| průměr / P95 snímku bez sondy | 29,2 / 37,1 | 20,9 / 23,9 | 19,0 / 22,2 |

Ve `regular` CPU snímek neomezuje (viz [render-cost.md](render-cost.md): omezení GPU); nezměřený zbytek 3,4–5,4 ms je tam větší než provoz.

### Jemný rozpis provozu (`stress`, nadhled; odhady, ms na snímek)

| Funkce | Podíl | Volání/snímek | µs/volání |
|---|---|---|---|
| `_advance` — vlastní tělo (bez vnořených) | 5,7 | 64 | 90 |
| `_clear_cars` (odstupy) | 3,8 | 76 | 50 |
| `_on_crossing` | 2,5 | 64 | 39 |
| `_crossing_obstacle` | 2,4 | 72 | 33 |
| `_crossing_limit` | 1,8 | 58 | 31 |
| `_crossing_presence` přepočet (1× za snímek) | 1,8 | 1 | 1 800 |
| `_leader` | 1,8 | 58 | 30 |
| `_cruise_speed` | 1,7 | 64 | 26 |
| `clear_pose` (vlastní tělo) | 1,0 | 68 | 14 |
| `RoadCar.pose` | 0,8 | 64 | 12 |
| `Train._locate_cars` (8,7× za snímek) | 1,4 | 8,7 | 156 |
| `train_crossing_limit` (bez přepočtu presence) | 0,6 | 3,8 | 147 |
| `traffic.process` (vlastní tělo: vlastnictví křižovatek, `_owners`) | 1,0 | 1 | 1 030 |

Po zavedení přepočtu vychází přejezdové kontroly dohromady na ≈ 9 ms (≈ 25 % aktualizace), přestože většina aut je daleko od jakéhokoli přejezdu — to byl důvod vyzkoušené „zóny přejezdů“.

## Provedené experimenty

### B: nejdelší krok pomalého snímku (přijato)

- **Změna:** `SLOW_FRAME_STEP` z 1/30 na 1/20 s; nová metoda `run_frame(delta)` (to, co dělá `_process`) a proměnná `slow_frame_step` pro srovnání. Strop dohánění `MAX_FRAME_CATCH_UP` (4/60 s) zůstává, takže snímky nad 50 ms mají stále 2 kroky a spirála zpomalování nevzniká. Snímky do 25 ms (60 FPS) používají beze změny jemný krok 1/60 s.
- **A/B na A7** (profil `cpu_step`, sonda vypnutá, střídavé pořadí a obrácené v druhé půlce, pevných 1280 × 768, pojistka vypnutá, vozidla jedou; průměr / P95 / CPU aktualizace v ms; dvě kola `stress`, jedno `regular`):

| Svět a pohled | krok 1/30 s | krok 1/20 s |
|---|---|---|
| `stress` nadhled, kolo 1 / 2 | 39,6 / 47,7 / 32,5 — 40,6 / 48,2 / 33,4 | 31,7 / 34,7 / 24,2 — 31,8 / 35,1 / 24,3 |
| `stress` kabina, kolo 1 / 2 | 40,6 / 53,2 / 33,9 — 41,8 / 50,1 / 35,1 | 31,5 / 37,8 / 25,0 — 31,7 / 38,0 / 25,1 |
| `stress` mapa, kolo 1 / 2 | 35,1 / 44,9 / 26,9 — 36,9 / 46,1 / 28,6 | 28,5 / 32,9 / 20,3 — 28,6 / 33,1 / 20,5 |
| `regular` nadhled / kabina / mapa | 29,1 / 20,9 / 19,0 (průměr) | 29,2 / 20,9 / 19,0 (průměr) |

- **Kvalita pohybu** (`tools/traffic_step_probe.gd`, PC, svět `stress`, 90 s simulace, stejné snímky pro každé nastavení; „jitter“ = délky snímků náhodně 28–52 ms):

| Snímek / krok | ujeto na auto | nejmenší odstup | překryvy | nejdelší čekání | kmitání rychlosti | kmitání natočení |
|---|---|---|---|---|---|---|
| 16,7 ms (60 FPS) | 4 981 | 20,0 | 0 | 18,0 s | 10,95 | 0,009 |
| 40 ms, 1/30 s | 4 870 | 19,9 | 0 | 36,6 s | 11,04 | 0,016 |
| 40 ms, 1/20 s | 5 085 | 20,0 | 0 | 12,1 s | 11,75 | 0,014 |
| jitter, 1/30 s | 4 965 | 19,9 | 0 | 36,2 s | 11,11 | 0,010 |
| jitter, 1/20 s | 5 064 | 19,8 | 0 | 36,1 s | 11,63 | 0,011 |
| 50 ms, 1/30 s | 5 214 | 20,0 | 0 | 17,9 s | 10,89 | 0,016 |
| 50 ms, 1/20 s | 4 980 | 19,9 | 0 | 36,1 s | 12,27 | 0,020 |

  Odstupy se drží (≥ 19,8 při předepsaných 21), žádný překryv, ujetá vzdálenost se liší do ±4 %, kmitání rychlosti je o 6–12 % vyšší, kmitání natočení nejvýš 0,020. Čekání ≈ 36 s se vyskytuje i při starém kroku (uváznutí na křižovatce), není to nový jev. Plynulost pohybu mezi snímky se nemění: každé auto se stále posune o skutečný čas snímku.
- **Finální ověření na A7** (`gameplay`, pojistka zapnutá, nový výchozí krok; průměr / P95 / max v ms):

| Pohled | `stress` před (P95) | `stress` po | `regular` po |
|---|---|---|---|
| mapa | 39,3 | 26,9 / 33,7 / 96,7 | 16,9 / 18,2 / 37,5 |
| nadhled blízko | 47,2 | 29,6 / 35,9 / 59,7 | 27,7 / 35,3 / 50,6 |
| kabina vlaku | 48,9 | 30,6 / 37,1 / 67,9 | 24,6 / 29,9 / 55,7 |
| řidič auta | 48,5 | 30,8 / 38,2 / 59,3 | 22,6 / 27,5 / 79,1 |
| řidič v mlze | 47,4 | 31,1 / 38,3 / 65,4 | 29,6 / 40,4 / 60,6 |

  Ve `stress` jsou teď všechny pohledy pod P95 40 ms (dříve 39–49) a pojistka stahuje rozlišení méně (nadhled 1088 × 653 místo 896 × 538). `regular` je beze změny; mlha ve `regular` (40,4 ms) zůstává těsně nad cílem — tam rozhoduje GPU, ne provoz. Jediný odlehlý snímek je 96,7 ms na mapě `stress`.
- **Regrese:** `Full` prošel (2 966 kontrol, 0 selhání); nový test `_slow_frame_traffic` (25 FPS a střídavé délky snímků 28–52 ms, 5 aut na dvou silnicích) ověřuje, že auta jedou, nepřekrývají se a neskáčou v natočení.

### A: ohraničení rezervovaných odboček (vráceno)

- **Změna:** `_remaining_gap` vrátil `INF`, pokud byl bod mimo obdélník celé odbočky zvětšený o `vlastní polovina + cizí polovina + TURN_GAP + 2`. To je konzervativní (vzdálenější tělesa mají odstup ≥ `TURN_GAP + 1`, což volající od `INF` nerozliší); obdélník se počítal jednou za odbočku.
- **Správnost:** koncový stav 90 s simulace `stress` měl s ohraničením i bez něj shodný otisk SHA-256 (pozice, natočení, rychlost, silnice a vzdálenost v odbočce všech aut).
- **Přínos:** čas provozu na PC 12 271 / 11 511 / 10 976 / 11 073 ms (vypnuto, zapnuto, zapnuto, vypnuto) je v šumu, odhadem ≤ 3 %. Důvod: `_remaining_gap` už má kruhový předfiltr a z ≈ 340 000 volání za 60 s jich jen ≈ 92 000 dojde k výpočtu kapsulového odstupu; zbytek je cena samotného volání. Vráceno.

### Zóna přejezdů (vráceno dříve)

Předfiltr smyček přes přejezdy dal ve `stress` rozdíl −3 až +1 ms s měnícím se znaménkem, P95 beze změny (podrobně v historii commitu `875ffd4` a v tomto dokumentu v dřívější verzi).

## Druhé kolo: vyhledávání uvnitř podkroku (indexy místo prohledávání všeho)

Navazuje na krok 1/20 s (`b56bdba`). Cíl: aby práce jednoho podkroku rostla s počtem **relevantních** objektů, ne s počtem všech kombinací aut a přejezdů. Commity: `199ee6c` (nástroje), `e81252d` (indexy), `04b9988` (vrácení mikrooptimalizací bez přínosu). Chování se nemění, simulační krok zůstává 1/20 s.

### 1. Složitost operací (N = auta, B = bloky přejezdů, C = přejezdy, T = odbočující auta, k = auta na téže hraně a směru, b_r / c_r = bloky a přejezdy téže silnice)

| Operace (volání na auto a podkrok) | Původně | Nově | Četnost |
|---|---|---|---|
| `_leader` (auto před sebou) | O(N) | O(k), údržba O(1) na aktualizaci auta | 1× na auto |
| `_on_crossing` | O(B + C) | O(b_r + c_r) | 1× na auto, plus při placení/parkování |
| `_crossing_obstacle` (v `clear_pose`) | O(C) | O(c_r) | ≈ 1,2× na auto |
| `_crossing_limit` | O(B) | O(b_r) | ≈ 1× na auto |
| `_turn_blocked` | O(B + C) | O(b + c) souvisejících silnic | při vjezdu do křižovatky |
| přítomnost aut na přejezdech (pro vlaky) | O(N·(B + C)) a klíč mezipaměti O(N) alokací **při každém volání** | O(N·(b_r + c_r)) jednou za snímek a změnu aut, klíč O(1) bez alokace | 1× na snímek |
| kandidáti pro odstupy (`_clear_cars`) | slovník kandidátů (hashe + pole) při každém dotazu; auto v seznamu aut O(N) **pro každého kandidáta** | pole bez hashování, členství se ptá jednou na dotaz | ≈ 1,3× na auto |
| stavba prostorové mřížky | O(N) na podkrok | O(N) na krok | 1× |
| vyhledání odbočujícího auta (`_remaining_gap`) | beze změny | beze změny: kruhový předfiltr už stačí (viz „Vráceno“) | |
| zbytek `_advance`, rychlosti, `sample_lane` | O(1) na auto | beze změny | |

Co zůstává nad lineárním: dotaz na odstupy navštíví všechna odbočující auta mimo okolní buňky (T na dotaz), takže hustá odbočující doprava roste jako N·T. U `stress` je T ≈ 4 a návštěv ≈ 125/snímek (≈ 3 % času), proto bez dalšího indexu.

### 2. Škálování na PC (`tools/traffic_scaling_probe.gd`, 1 podkrok, snímek 40 ms, ms na snímek provozu; min. ze 3 kol)

Sada světů: 8 svislých silnic, volitelně 3 vodorovné (hustá síť = křižovatky), 0–8 kolejí přes 2–8 silnic. „Vypnuto“ = původní vyhledávání, „zapnuto“ = indexy.

| Svět | Aut | Přejezdů | Vypnuto | Zapnuto | Rozdíl |
|---|---|---|---|---|---|
| řídká síť, 8 přejezdů | 4 / 8 / 16 / 32 | 8 | 0,141 / 0,324 / 0,758 / 1,784 | 0,152 / 0,313 / 0,655 / 1,447 | +8 % / −3 % / −14 % / −19 % |
| hustá, rozptýlená auta | 32 | 0 / 2 / 8 / 16 / 32 | 1,93 / 2,11 / 2,24 / 2,34 / 2,81 | 1,72 / 1,80 / 1,83 / 1,79 / 2,03 | −11 / −14 / −19 / −24 / −28 % |
| řídká, rozptýlená auta | 32 | 32 | 2,49 | 1,86 | −25 % |
| auta vlevo, přejezdy na druhém konci světa | 16 | 0 / 2 / 8 / 16 | 0,669 / 0,716 / 0,746 / 0,823 | 0,646 / 0,644 / 0,650 / 0,646 | +23 % → **0 %** |
| všechna auta na jedné silnici | 24 | 0 / 8 | 1,07 / 1,41 | 1,00 / 1,22 | −7 / −14 % |
| mnoho odbočujících aut (u křižovatek) | 24 | 0 / 8 | 1,30 / 1,52 | 1,19 / 1,29 | −8 / −15 % |
| fixture `stress` / `regular` (jako na tabletu) | 32 / 10 | 12 / 6 | 2,71 / 0,71 | 2,27 / 0,67 | −16 % / −6 % |

- **Přidání vzdáleného přejezdu už nestojí nic:** s 16 přejezdy na vzdálených silnicích je snímek stejný jako bez nich (0,646 ms), dřív rostl o 23 %.
- **Vliv přejezdů na hustý svět:** z +0,88 ms (0 → 32 přejezdů, +46 %) na +0,32 ms (+18 %); zbytek je skutečně relevantní práce (auta u přejezdů, závory).
- **Exponent růstu s počtem aut** (8 → 32 aut, řídká síť): z ≈ 1,23 na ≈ 1,10 (log poměru ceny / log poměru aut). Zbylý nadlineární růst je dynamický: s více auty se víc čeká a víc dvojic je blízko.

### 3. Počty navštívených kandidátů a přesných kontrol (na snímek, `vypnuto → zapnuto`)

| Svět | Aut projitých `_leader` | Přejezdů/bloků navštívených | Přesných geometrických testů přejezdů | Kandidátů pro odstupy (beze změny) |
|---|---|---|---|---|
| `stress` fixture | 900 → 76 | 2 186 → 532 | 70 → 72 | 245 |
| `regular` fixture | 87 → 16 | 675 → 152 | 21 → 21 | 124 |
| 32 aut, 32 přejezdů, hustá síť | 747 → 25 | 3 173 → 242 | 26 → 25 | 386 |
| 32 aut, 32 přejezdů, řídká síť | 921 → 74 | 3 081 → 385 | 55 → 55 | 142 |
| 16 aut vlevo, 16 přejezdů vpravo | 237 → 51 | 585 → **0** | 0 → 0 | 81 |

Přesné testy (`_in_block`, `_occupies` s hledáním nejbližšího bodu křivky) se nesnižují: jejich počet určuje, kolik aut skutečně stojí u přejezdu. Snižují se jen návštěvy, kde se nic nenajde. Počet dotazů na zatáčky (`_remaining_gap`) je ≈ 125 na snímek a jen ≈ 1 skončí přesným výpočtem.

### 4. Tablet (Galaxy Tab A7), A/B v jedné sestavě

`cpu_index` (`-Profile cpu_index`): sonda vypnutá, pevných 1280 × 768, pojistka vypnutá, vozidla jedou, 2 s zahřátí, 8 s měření, každá varianta 2× v obráceném pořadí; ve světě `stress` dvě kola. CPU aktualizace (ms), potom P95 snímku (ms).

| `stress` | vypnuto | jen přejezdy | jen vedoucí auto | jen kandidáti | **vše** |
|---|---|---|---|---|---|
| nadhled, CPU | 24,8 | 23,8 | 24,2 | 24,3 | **22,6** |
| kabina vlaku, CPU | 25,6 | 24,4 | 25,0 | 25,1 | **23,2** |
| mapa 2D, CPU | 21,0 | 20,1 | 20,4 | 20,5 | **19,1** |
| nadhled, P95 | 35,4 | 35,5 | 34,9 | 35,0 | **33,6** |
| kabina, P95 | 37,5 | 35,3 | 38,5 | 37,0 | **34,4** |
| mapa, P95 | 33,6 | 34,1 | 33,0 | 32,7 | **32,6** |

Druhé kolo `stress` (vypnuto → vše): CPU 24,9 → 22,6 / 25,8 → 23,3 / 21,3 → 19,2, P95 35,5 → 33,5 / 37,1 → 34,7 / 34,2 → 32,1. Třetí kolo (sestava s mikrooptimalizacemi, viz níže): 25,0 → 22,4 / 25,9 → 23,1 / 21,1 → 19,0.

| `regular` | CPU vypnuto → vše | P95 vypnuto → vše |
|---|---|---|
| nadhled | 16,1 → 15,2 (druhé kolo 16,1 → 15,4) | 38,4 → 36,8 |
| kabina | 14,6 → 14,1 (14,6 → 14,0) | 24,6 → 23,7 |
| mapa | 11,1 → 10,6 (11,2 → 10,4) | 22,8 → 22,0 |

- Samostatné přínosy se téměř sčítají: přejezdy −1,0 až −1,5 ms, vedoucí auto −0,6 ms, kandidáti −0,6 až −0,8 ms, dohromady −2,1 až −2,8 ms.
- **Kombinovaný přínos oproti `b56bdba`:** `stress` CPU aktualizace −9 % (−1,9 až −2,8 ms podle pohledu a kola), P95 −0,9 až −3,1 ms; `regular` −4 až −6 % (−0,5 až −0,9 ms).
- **Ověření s pojistkou (`gameplay`):** `stress` (skutečná pojistka rozlišení, finální kód): P95 **31,5 / 33,5 / 33,8 / 34,3 / 35,7 / 36,0 / 36,4 ms** (mapa, parkoviště, depo, blízký nadhled, kabina, řidič, řidič v mlze) proti 33,7 / 35,8 / 35,3 / 35,9 / 37,1 / 38,2 / 38,3 ms po kroku 1/20 s (−1,4 až −2,3 ms). Všechny pohledy jsou pod cílem 40 ms s rezervou ≥ 3,6 ms. Pojistka zasahuje méně: depo a blízký nadhled zůstávají v plném 1280 × 768 (dříve 1088 × 653). `regular` beze změny (P95 18,1 / 24,6 / 27,8 / 35,1 / 29,7 / 27,3 / 40,1 ms proti 18,2 / 24,4 / 28,1 / 35,3 / 29,9 / 27,5 / 40,4); mlha ve `regular` (40,1 ms) je omezena GPU.

### 5. Replay a regrese

- **Deterministický replay** (`tools/traffic_scaling_probe.gd --mode=replay`): 8 scénářů × 20 kontrolních bodů (po 75 snímcích, snímky 16–60 ms), SHA-256 přes přesné hodnoty polohy, natočení, rychlosti, silnice, hrany, pokroku, odbočky, plánu, volby trasy, čekání, předjíždění, držení křižovatek, závor a hlav vlaků. Scénáře: 16 aut/8 přejezdů, 32/32, 24 na jedné silnici, 24 odbočujících, 16 vlevo/16 přejezdů vpravo, řídká síť, a fixtury `stress` a `regular` (vlaky, závory, autobusy). **Výsledek: 0 rozdílů ze 160 bodů** proti stavu před indexy, s indexy i s každým vypnutým; dva běhy téhož kódu se také shodují.
- **Test v sadě** (`_traffic_index_equivalence`): dva identické světy (14 aut, tedy s mřížkou, 4 silnice, 2 koleje, vlak), indexy zapnuté a vypnuté, 700 snímků různé délky; koncový stav všech aut, vlaku i závor je shodný.
- `Full` 2 968 kontrol, 0 selhání; `Story` 80 kontrol, 0 selhání. Ukládání, načítání a Zpět/Znovu pokrývá `world_store` v `Full`.
- Indexy se obnovují při každé změně sítě (`rebuild_crossing_blocks`) a drží se ověřením, že odpovídají aktuálním seznamům; pokud ne, použije se původní prohledávání.

### 6. Vráceno a zamítnuto

| Experiment | Výsledek | Důvod |
|---|---|---|
| Indexy bez mezipaměti přítomnosti na přejezdech (první verze) | **vráceno ještě před commitem**: na A7 CPU +1,8 ms (24,8 → 26,6) | zrušená mezipaměť zvýšila přesné testy ze 70 na 161 na snímek (při každém volání vlaku znovu `get_closest_offset`); oprava: mezipaměť zpět s levným klíčem |
| Mikrooptimalizace: `refresh_visual` a `car_locations` bez pole při každém volání, předtest dosahu odbočky před voláním `_remaining_gap`, příznak platnosti indexu | **vráceno** (`04b9988`) | A7: `idx_off` 25,0 vs 24,8–24,9 ms před nimi, `idx_all` 22,4 vs 22,6 ms, samostatně kandidáti 24,3 / 24,3; zisk ≤ 0,2 ms, v šumu |
| Index rezervovaných zatáček (prostorová registrace obalů) | **neprovedeno** | počet volání `_remaining_gap` klesl s předtestem 125 → 1 na snímek bez měřitelné úspory na A7 (≤ 0,2 ms); návštěva odbočujících kandidátů je podle odhadu ≈ 3 % času (≈ 0,75 ms) i při dokonalém indexu, údržba obalů při každé aktualizaci odbočujícího auta by část úspory spotřebovala |
| Obdélníkový obal odbočky (dříve) | vráceno | přesný, ale ≤ 1 ms; viz předchozí kapitola |
| Zóna přejezdů (dříve) | vráceno | −3 až +1 ms; indexování podle silnice je správné řešení téhož |
| Pevná simulace 30 Hz s interpolací | neprovedeno | krok 1/20 s už dává P95 ≤ 38,3 ms; zásah do časování vlaků a závor |

## Jednorázové záseky vs. průběžná zátěž

- **Průběžná zátěž** je přes 95 % problému: provoz a vlaky se počítají v každém snímku (≈ 24 + 4 ms ve `stress`).
- **Záseky:** nejdelší jednotlivý snímek při měření ve `stress` je 55–78 ms (`ab_*.json`, max). Nejdelší jednotlivé volání v jemné instrumentaci: `_advance` 6,7–7,6 ms, `traffic.process` až ≈ 50 ms v nejhorším snímku (několik aut zároveň v křižovatce, `free_exit` 4,2–4,5 ms, `train_crossing_limit` 2,8 ms). Příprava světa a studený vstup jsou v [render-cost.md](render-cost.md).

## Vysvětlení rozdílu: kolik z 39 ms je CPU?

Při snímku ≈ 41 ms bez sondy (`stress`, nadhled) je hlavní aktualizace 34,3 ms (83 %), vykreslovací fáze ≈ 5 ms a zbytek ≈ 2 ms čekání. Aktualizace se tedy skutečně rovná změřenému času snímku; pozastavená simulace snímek zkrátí na ≈ 26 ms. Cíl P95 ≤ 40 ms vyžaduje ≈ 8–9 ms úspory na snímku; samostatné mikrooptimalizace přejezdů o ≈ 1 ms ho nedosáhnou. Dosáhla ho až změna počtu průchodů (krok 1/20 s, ≈ 8–9 ms úspory CPU aktualizace).

## Doporučení po experimentech (od největšího přínosu)

1. **Nechat krok 1/20 s a indexy a posoudit jízdu na tabletu s dítětem.** Při snímku ≈ 40 ms se provoz počítá jedním krokem 40 ms místo 2 × 20 ms; na PC se odstupy ani čekání nezhoršily, ale vzhled jízdy v zatáčkách a před přejezdy má posoudit oko. Kdyby byl rozdíl vidět, vrátit 1/24 s (≈ 41,7 ms): pokryje snímky jen do 41,7 ms, tedy jen část úspory. Indexy chování nemění (bitově shodný replay), jejich riziko je nižší.
2. **Nezměřený zbytek aktualizace (3–5 ms) a `WorldView.sync` (3,6 ms).** Spustit existující profil `breakdown` na `stress` (odčítání po skriptech) a rozdělit stanice, stavby, postavičky, zahrady, depa a UI. Je to největší neznámá po zásazích do provozu.
3. **Vlastní tělo `_advance` a rychlosti** (nejdražší zbytek provozu: ≈ 19 % `_advance` a `cruise_speed` ≈ 9 %): `sample_lane` vrací slovník při každém volání (`_bend_speed` dvakrát na auto a podkrok), opakovaná čtení `network.edges[...]` a `_trim`. Vyžaduje přesnou rovnost výsledků (parametry jsou spojité), takže jde jen o odstranění alokací, ne o tabulku; odhad ≤ 1–2 ms, dokazovat replayem.
4. **Index rezervovaných zatáček** až při hustém provozu s mnoha odbočujícími auty; ve `stress` je odhad úspory ≤ 0,75 ms (viz „Vráceno a zamítnuto“).
5. **Pevná simulace 30 Hz s akumulátorem a interpolací vykreslení** má smysl, jen pokud bude potřeba víc, než dává krok 1/20 s; zásah do časování vlaků, závor a vzhledu pohybu je největší.
6. **GDExtension (C++) pro geometrii** zatím nemá důvod: největší vnořená funkce `_remaining_gap` tvoří jen ≈ 3–6 % času `_advance` a většinu jejích volání ukončí předfiltr dřív, než dojde na geometrii.

## Soubory

- `scripts/cpu_probe.gd` — sonda
- `scripts/road_traffic.gd` — `SLOW_FRAME_STEP`, `run_frame`
- `tools/traffic_scaling_probe.gd` — škálování a deterministický replay (`--mode=scale|replay`, `--flags=`), `scripts/simulation_stats.gd` — počítadla
- `scripts/road_traffic.gd`, `scripts/road_car.gd` — indexy (`idx_*`), `tests/advanced_play_test.gd` — `_traffic_index_equivalence`
- `tools/traffic_step_probe.gd` — kvalita pohybu při různých krocích (`godot --headless --path . --script res://tools/traffic_step_probe.gd -- --fixture=stress --seconds=90`)
- `scripts/road_traffic.gd`, `scripts/train.gd`, `scripts/world_state.gd`, `scripts/view3d/world_view.gd`, `scripts/view3d/view_mode.gd` — hrubé sondy
- `experiments/view3d/comparison.gd`, `experiments/view3d/tablet_entry.gd`, `tools/experiment-3d-android.ps1` — profil `cpu_cost`

## Revize před začleněním do main

- **Nalezená a opravená chyba:** mezipaměť přítomnosti aut na přejezdech (`_crossing_presence_indexed`) se klíčovala snímkem a čítačem měněným jen krokem provozu. Auto přesunuté zvenčí (tažení, parkování, načtení světa) ve stejném snímku jako předchozí dotaz proto dalo starou odpověď. Test `_presence_cache_external_changes` to prokázal (3 rozdíly oproti plnému průchodu). Oprava: místo čítače se porovnává podpis aut (instance, poloha, natočení, silnice, cílová silnice) v předalokovaných polích, bez alokací; invalidace tedy nenastává při každém dotazu.
- **Pomalé snímky:** `tools/traffic_step_probe.gd` na `stress` a `regular` při 35, 40, 50, 52 ms, náhodných 28–52 a 40–60 ms: žádné překryvy aut (nejmenší mezera ≈ 20), podíl čekání a trvání nejdelšího čekání jako při krocích 1/30 s.
- **Replay:** 160 kontrolních bodů bitově shodných s indexy zapnutými i vypnutými a shodných se stavem před opravou. `Full` 2 971 kontrol, `Story` 80.
- **A7 (`gameplay`, pojistka běží):** `stress` P95 31,2–36,6 ms ve všech pohledech, `regular` 18,1–35,7 ms; výjimka `regular` řidič v mlze 40,5 ms (omezuje GPU).
- **Neověřeno:** vizuální plynulost kroku 1/20 s na tabletu jsem nepozoroval, pouze numericky (skoky natočení, mezery, čekání).

## Třetí kolo (2026-11-21): nový profil po indexech a alokace

Základ `96bcb60` (`main` po začlenění). A7, `stress`, `cpu_cost`, sonda zapnutá, ms na snímek, průměr dvou běhů.

| Pohled | Aktualizace celkem | `traffic.process` (z toho `_advance`) | `train.process` | `controller.process` (z toho `view.sync`) | Zbytek mimo sondy |
|---|---|---|---|---|---|
| mapa 2D | 20,3 | 11,8 (10,2) | 3,7 | – | ≈ 4,8 |
| nadhled | 24,3 | 11,6 (10,1) | 3,7 | 3,8 (3,6; vlastní 1,7) | ≈ 5,1 |
| kabina | 25,2 | 11,8 (10,2) | 3,7 | 4,6 (3,7) | ≈ 5,1 |

`regular` nadhled: 14,8 celkem (provoz 5,0, vlaky 1,9, `controller` 3,3, zbytek ≈ 4,6).

- **Nezměřený zbytek (≈ 5 ms na A7): příčina není prokázána.** Rozlišuji měření a hypotézy:
  - *Měření A7 (`cpu_cost`, tabulka výše):* aktualizace celkem 24,3 ms (nadhled) a součet sond provozu, vlaků a `controller.process` ≈ 19,2 ms; zbytek ≈ 5 ms je **rozdíl** mezi časem od začátku kroku po signál před kreslením a sondami, ne přímo změřená položka.
  - *Měření PC (headless, `tools/process_cost_probe.gd`, `stress`):* každý zpracovávající uzel zavolán ručně se stejným krokem a časován po skriptech: provoz 2,07 ms, vlaky 0,79, závory (`rail_feature`) 0,25, vše ostatní dohromady < 0,1 ms; celkem 3,2 ms ze 97 uzlů. Ukazuje jen to, že mezi **skripty** (`_process`) nic dalšího nestojí; netýká se Androidu, a nezahrnuje práci, kterou engine dělá mimo ruční volání (viz dále).
  - *Hypotézy (neověřeno na A7):* interní zpracování uzlů a stromu scény, aktualizace a rozesílání transformací (`position`/`rotation` 32 aut a vagonů, 3D uzly), notifikace uzlů, signály a odložená volání, překreslení 2D uzlů (`queue_redraw` a `_draw` při změně), synchronizace s vykreslováním před signálem `frame_pre_draw`, a fáze aktualizace, které sondy nezachycují (např. zbylé `_process` při jiném pořadí volání než na PC, časovače, zvuk). Nelze je rozlišit bez měření přímo na A7 (např. sonda kolem jednotlivých uzlů nebo postupné vypínání skupin uzlů) a nepřisuzuji je jednotlivě enginu ani skriptům.
  - Přepis `position`/`rotation` na jedno `transform` by změnil zaokrouhlení natočení a tím průběh simulace, proto nezkoušeno.
- Jemný rozpis provozu na PC (po indexech, ms na snímek, vlastní čas): `_advance` tělo 0,57, `_clear_cars_grid` 0,48, `_crossing_presence` 0,41, `_crossing_obstacle` 0,30, `_on_crossing` 0,24, `_cruise_speed` 0,22, `Train.car_locations` 0,22, `_crossing_limit` 0,21, `train_crossing_limit` 0,19, `_remaining_gap` 0,18, `pose` 0,14. Profil je plochý, nejdražší položka je 0,6 ms z 3,3 ms na PC.

| Experiment | Měření A7 (CPU update, 2 běhy střídavě) | Výsledek |
|---|---|---|
| **`lane_frame`: `pose()` a `_bend_speed` bez slovníku** | nadhled 22,88 → 22,51 ms, kabina 23,58 → 23,20 ms, mapa 19,22 → 19,16 ms (oba páry shodně) | **přijato**: −0,37 ms (−1,6 %), stejná aritmetika, replay 160/160 bitově shodný, škáluje s počtem aut |
| klíč pozice vozidla ve `WorldView.sync` aktualizovaný na místě (bez pole na vozidlo) | nadhled +0,14, kabina +0,05, mapa +0,02 ms | **vráceno**: bez přínosu |
| mikrooptimalizace z minulého kola (`refresh_visual`, `car_locations`) | viz předchozí kapitola | zůstávají vráceny |

Závěr: po indexech je profil provozu plochý (nejdražší jednotlivá položka ≈ 0,6 ms z 3,3 ms na PC) a ≈ 5 ms aktualizace na A7 zůstává nevysvětleno, viz hypotézy výše. Přenos jen změněných vozidel do 3D a dávkové pohyby jsou nápady, ne změřená řešení. Nepřidávám další cache ani indexy.

Závěrečné ověření této větve (A7, `gameplay`, pojistka běží): `stress` P95 30,9 / 33,7 / 34,0 / 34,3 / 35,7 / 36,6 / 36,3 ms (mapa, parkoviště, depo, nadhled, kabina, řidič, řidič v mlze), `regular` 18,3 / 24,6 / 27,5 / 36,4 / 29,6 / 27,6 / 40,0 ms. `Full` 2 971 kontrol bez selhání, replay 160/160 shodný.
