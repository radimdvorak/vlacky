# Maintenance VI – oddělení 2D a 3D vykreslování

Stav: **Maintenance VI dokončena** (2026-12-10). Do `main` sloučeny squash commity VI-A + VI-B1 (`3946a08`), VI-B2 (`78c263a`, bez produkční změny), E5 + VI-C (`f4b07dc`, jen harness a dokumentace) a VI-E (závěrečné benchmarky). Jedinou produkční změnou proti vydání 0.32.0 (`174523c`) je VI-B1; `scripts/` je od `3946a08` beze změny. VI-D uzavřena bez změny architektury. Závěrečné shrnutí je v kap. 15. Verze, tagy ani vydávací pipeline se nezměnily; benchmarkové a diagnostické přepínače jsou jen v `experiments/`, `tests/` a `tools/` (vyloučeno z exportu) a produkční výchozí hodnoty jsou „vše zapnuto“.

VI-B1 = čtyři samostatné optimalizace ve vzoru O1 (hřiště, loďky, přejezdy, odpočet čekajícího vlaku); výsledky v kap. 10, podrobně [work/maintenance-vi-b1-results.md](maintenance-vi-b1-results.md).

## 1. Výchozí revize a větve

- Referenční produkční revize: **`174523c`** (`docs(changelog): release 0.32.0`). Vydávací workflow „Vydání z changelogu“ doběhl úspěšně (podepsání a publikace `success`); na `main` nepřibyl další commit. `gh release list` v tomto repozitáři ale vrací prázdný seznam, místo zveřejnění jsem neověřoval.
- `maintenance/vi-a-rendering-audit`: audit, harness (bez sond), dokumentace, JSON z PC a A7. **Toto je větev k pushi.**
- `maintenance/vi-a-diag-probes` @ `5e54db9`: totéž plus dočasné per-skriptové sondy (`DO NOT MERGE`, jen pro opakování diagnostiky). Pracovní SHA sond `53898ca`/`6c565ab` = zde `c6f1d6f`/`5e54db9`.
- `maintenance/vi-b1-rendering-optimization` (zachována): **VI-B1**, vychází z `300f47d`: metodické uzavření VI-A, fixtury S1–S4, B1A–B1D, testy, měření, nástroj pro deterministické vizuální porovnání (`tools/b1-contact-sheet.ps1`, `tests/b1_visual_checks.gd`) a dokumentace. Obsah obou větví `maintenance/vi-a-rendering-audit` a této je v `main` jedním squash commitem.
- `maintenance/vi-a-diag-probes` @ `5e54db9` (zachována, pushnutá): dočasné sondy, **`DO NOT MERGE`, v `main` nejsou** (v `scripts/` není žádné volání `d_begin`/`d_end`).
- Pozor na historii: sondy jsou v pracovní větvi **před** `c9178a5`/`98eb8b0`, proto tyto commity nejsou „čisté“. Čisté APK plynulosti jsou z `e9d7262` (PC `cbd4379`).

Podrobnosti: [2D audit](maintenance-vi-a-2d-audit.md), [3D audit](maintenance-vi-a-3d-audit.md), [měření a mobilní příkazy](maintenance-vi-a-measurement.md), JSON [PC](benchmarks/maintenance-vi-a-pc-2026-12-09.json) a [A7](benchmarks/maintenance-vi-a-a7-2026-12-09.json).

## 2. Architektura (shrnutí)

- Simulace a stav žijí v 2D uzlech (`Train`, `RoadCar`, `Boat`, `Cargo`, `RailFeature` a podtřídy, `Depot`, `Garden`, `Playground`, `RailJunction`); 3D (`WorldView.sync()`/`update_live()` z `ViewMode._process`) je čte přes `WorldState` DTO a `Main.request_*`. Tyto uzly **nelze vypnout** (`visible`, `process_mode`): čtou je simulace, zvuk i 3D (`is_visible_in_tree()` v `cargo.gd`, `rail_feature.gd`, `world_state.gd` aj.).
- Přepnutí do 3D nastaví jen `canvas_cull_mask = OVERLAY_BIT` (`view_mode.gd:334`) a zapne `SubViewport`; **ořez zastaví rasterizaci, ne `_process` ani GDScript `_draw()` po `queue_redraw()`**. Proto 2D kresba ve 3D dál stojí CPU.
- Jediný zavedený vzor potlačení je **O1** (`cargo.gd`: `_draw` skončí při `canvas_cull_mask & visibility_layer == 0`, uzel se zapíše do skupiny `cargo_culled_figures`, `ViewMode` při návratu volá `redraw_after_cull`) a **O2** (cache trojúhelníků vzhledů osob). Atmosphere už ve 3D skrývá sám sebe.
- Ve 2D je 3D strom skoro nečinný: `ViewMode._process` končí na `MAP`, viewport je `UPDATE_DISABLED`. Běží jen `LampLighting._process`, `StaticLampLight._process` a případný dojezd stínových masek. Změny světa za 2D řeší `_geometry_dirty` + podpis přestavby + `generation`; ty se nesmí obejít.
- Úplné schéma a mapa závislostí: [2D audit, A1](maintenance-vi-a-2d-audit.md).

## 3. Měření (stručně)

Metodika: produkční nastavení, živá simulace (ujeté vzdálenosti ověřeny), plynulost a diagnostika odděleně (diagnostické sondy zvedají `main_update` na PC o ~0,4–1,8 ms/f, na A7 v 3D o 3,8–6,0 ms/f, proto jsou per-skriptové hodnoty **horní odhady**). Opakování: PC 3× plynulost, 2× diagnostika; A7 3× `stress`, 1× `regular`, diagnostika 1×. Teploty A7 26–30 °C.

**PC (RTX 4060, 1280×720):** P95 všude pod limitem 33,3 ms (`regular` 4,8–7,1 ms, `stress` 9,7–14,5 ms). Přepnutí: studený vstup do 3D ~360–500 ms (`switch_diag` 363–394, `post3d_diag` 494–497), teplý 5–7 ms (`set_mode`), první snímek po prvním teplém vstupu ~200 ms.

**Galaxy Tab A7:** `regular` všechny pohledy ≤ 33,9 ms. `stress` 2D mapa 34,1 ms (rozsah běhů 33,95–40,79), 3D 41,0–52,0 ms (`driver` 52,0, `crowd` 51,3, `cab` 43,8); **P95 neprochází limitem 40 ms** a P50 je přitom 31,8–35,8 ms, tedy velká část problému je rozptyl snímků. Časově ~85 % snímku je CPU `main_update` (28–30 ms), GPU `render_phase` 3,9–5,3 ms. Studený vstup do 3D 1,6–1,8 s; ustálené přepnutí 3D→2D `set_mode` 7,6–11,7 ms, 2D→3D 17,6–22,6 ms (první teplé až 108 ms).

**Rozpad `main_update` na A7 (`stress/near`, diagnostika):** simulace 16,7 ms (`traffic.advance` 13,0), kategorie „3D sync/ctrl“ 11,9 (z toho vlastní `view.sync` 5,9), 2D `_draw` 1,4, ostatní `_process` 2,1, neměřený zbytek 1,5 (součet 33,6 ms). Platí pro průměrný snímek z jednoho diagnostického běhu (+3,8–6,0 ms režie sond); poměr je robustní, přesné podíly a P95 ne (viz E5).

## 4. Hypotézy: potvrzené a vyvrácené

| Hypotéza | Výsledek |
|---|---|
| Počet překreslení census = cena | **Vyvráceno.** `Weather._mist` 1 616 překreslení = 2,8 µs/f; `rail_feature` 1 300–2 400 překreslení = 0,4 ms/f (PC), 0,43–0,56 ms/f (A7). |
| „Node2D bez skriptu“ je významná režie | **Upřesněno.** Je to `Train._wait_indicator`: PC 0,05–0,19 ms/f, A7 0,35–0,49 ms/f. |
| Po O1+O2 je 2D kresba ve 3D zanedbatelná | **Vyvráceno částečně.** Zbývá ~0,65 ms/f na PC a ~1,4 ms/f na A7 (diag) ve `stress`, tj. do ~4 % snímku; největší jsou přejezdy, odpočet, kouř. |
| Nejdražší je 2D kresba zdánlivě běžných prvků (auta, postavičky) | **Vyvráceno.** `road_car._draw` 11–14 µs/f PC; `cargo` po O1 2–4 µs/f. |
| Hřiště, loďky a zahrada jsou drahé při aktivní hře | **Potvrzeno pro hřiště a loďky** (viz tabulka), zahrada nezměřena (v běhu nikdo nezaléval). Nebyly v původním censu a fixture `regular`/`stress` je nemá. |
| 3D svět ve 2D spotřebovává zásadní CPU | **Nepotvrzeno.** `sync`, LOD i render jsou ve 2D 0 ms/f; zbytek (lampy, dojezd stínových masek, paměť) nezměřen kvůli chybějícím fixturám. |
| Hlavní brzda A7 ve 3D je 2D kresba | **Vyvráceno pro průměrný snímek** (P95 viz E5). Dominuje simulace (`traffic.advance` 13 ms/f) a `view.sync` (~6 ms/f); 2D kresba je ~1 ms/f. |
| `_refresh_cab_picker` je >90 % přepnutí 3D→2D | **Přehnané** (review): platí jen pro první odchod z 3D (PC 8–23 ms); ustálený cyklus 1,9–3,5 ms. Příčinu uvnitř nikdo nerozložil. |

## 5. Prioritizace kandidátů

Hodnoty „CPU“ = vlastní (exkluzivní) čas za snímek, PC / A7, **horní odhad z diagnostiky**. „Prokázáno“ = naměřeno, ne že úspora bude stejná (část času musí zůstat, například guard).

| # | Kandidát | Režim | Volání (8 s, PC stress) | CPU PC / A7 (ms/f) | Odstranitelná část | Riziko | Náročnost | Doporučené řešení | Stav |
|---|---|---|---:|---|---|---|---|---|---|
| 1 | `Playground._draw` + `refresh()` ve `step()` | 3D, aktivní houpačka/kolotoč/skluzavka | 1×/f na hřiště | 1,35 (1 hřiště), 7,1–8,0 (6) / 4,5 (1), 26 (6) | téměř celá kresba (pozice dětí a `swing_angle` musí zůstat) | nízké | nízká | vzor O1 v `_draw` + obnova při návratu. Gatovat jen `_draw`/`queue_redraw`; `Playground.refresh()` volá i `sync_lamps()`, `pose_children()` a `set_process()` a ty se vynechat nesmí (`playground.gd:97–123`) | **Prokázáno** (jen scénáře s hřištěm) |
| 2 | `Boat._draw` | 3D, plující loďky | 4×/f při 4 lodích | 0,39–0,48 / 2,0–2,5 | téměř celá kresba | velmi nízké (3D čte `read_boats`) | nízká | O1 | **Prokázáno** (scéna `boat_streams`) |
| 3 | `RailFeature._draw` přejezdů | 3D i 2D, vlak v dosahu | 1 780–2 380 | 0,40–0,44 (0,47 varianta B) / 0,43–0,56 | kresba (závory a světla); `_process` ponechat | nízké (hlídat stav závory při návratu do 2D) | nízká | O1 pro `kind == "crossing"` | **Prokázáno** |
| 4 | `Train._wait_indicator` | 3D, vlak čeká na odjezd | ~580 | 0,05–0,19 / 0,35–0,49 | kresba (2D bublina) | velmi nízké | nízká | O1 pro uzel `_wait_indicator` | **Prokázáno** |
| 5 | `Smoke` (`_draw`, `_process`, `_covered`) | 3D, celoročně (varianta B) | 724 (2D), 575 (3D `near`) | 0,33 (PC, B celkem, stress) / A7 jen `_draw` 0,16–0,26 (baseline), `_process` v B neměřeno | většina (3D má vlastní `ChimneySmoke`) | střední (kouř po návratu začne z prázdna; testy volají `_smoke._process`) | střední | gate na `_draw` i `_process` ve 3D + čistý start při návratu | **PC prokázáno, A7 částečně** (variantu B změřit) |
| 6 | `VehicleAtlas` + `RoadCar` kresba | 3D | 140–180 | 0,02–0,06 / 0,2–0,26 | kresba + atlas `UPDATE_ONCE` ve 3D | nízké | nízká | O1 v `RoadCar._draw` | **Prokázáno**, malé |
| 7 | `Landscape._prepare_pending` | 3D, zbývající dlaždice | – | 0,003–0,004 / **0,40–0,54** | neznámá; na PC nic, na A7 něco staví | nízké | nízká | nejdřív zjistit, co a proč staví na A7 | **Naměřená cena** (A7), **příčina je hypotéza**; velký rozdíl PC/A7 |
| 8 | `RailCrossings._process` (podpis každý snímek) | 2D i 3D | každý snímek | 0,05 / ~0,17 (odhad) | skoro celé po zavedení invalidace | střední (editace, Zpět/Znovu) | střední | invalidace z `WorldState.edited` | Hypotéza, malé |
| 9 | `RoadCar._process` (`seat.rotation`) | vždy | 32×/f | 0,045 / ~0,25 | možná celé | střední (3D čte `Seat.rotation`) | střední | nejdřív zmapovat zápisy `rotation` | Hypotéza |
| 10 | `Garden` (zalévání), `Depot._roof`, `Weather._mist` | 3D | – | zahrada nezměřena; depo 0; mlha 0,003 | – | – | – | zahradu ověřit scénářem se zaléváním; ostatní **neřešit** | Vyvráceno / nezměřeno |
| 11 | Jednorázová cena přepnutí 3D→2D (`_refresh_cab_picker`, `_resize`) | přepnutí | – | první odchod 8–23 ms (PC), 12–48 ms (A7); ustáleně 2–3 ms (PC), 8–12 ms (A7) | část | nízké | nízká | rozložit sondami, případně v `MAP` jen skrýt ovládání | Hypotéza |
| 12 | 3D lampy a stínové masky ve 2D, paměť držená po resetu | 2D po 3D | – | nezměřeno (fixture bez lamp; PC masky vypnuté; Android CLI nemá `-Post3dDiag`) | neznámá | nízké–střední | střední | doplnit fixture a měření, jinak neřešit | **Nezměřeno** |

**Hrubý odhad pro VI-B (A7 spíše dolní, řádek 5 bez `_process` ve variantě B):** součet řádků 3–6 pro `stress` bez hřiště a loděk je ~0,8 ms/f na PC a ~1,2–1,6 ms/f na A7 (PC horní odhad; A7 podhodnocené u kouře). To odpovídá 3–5 % snímku a samo nedostane `stress` 3D pod 40 ms P95. Hřiště a loďky při aktivní hře stojí mnohem víc a jsou nejvýraznější přínos.

## 6. Navržené malé experimenty

1. **E1 – hřiště a loďky (O1):** implementace v jednom commitu, A/B na A7 se scénami `gameplay_playground` a `gameplay_boat_streams` (redukovaná sada, ABBA), kontrola vzhledu po návratu do 2D z reálného renderu.
2. **E2 – přejezd + odpočet vlaku (O1):** `stress`, A/B na A7, cíl ~0,8–1,0 ms/f.
3. **E3 – kouř ve 3D:** sondou v produkční variantě B na A7 změřit `Smoke._process`/`_covered`, pak gate.
4. **E4 – `Landscape._prepare_pending` na A7:** log, co a kolik dlaždic se staví ve 3D po vstupu; pokud trvale, pozastavit při ořezu.
5. **E5 – rozptyl P95 na A7:** P50 je 32–36 ms, P95 41–52 ms. Atribuce nejpomalejších snímků (co v nich běží: dopravní mřížka, atlas, `_refresh_wishes`, GC) před jakoukoli další optimalizací, protože 2D kresba tuto mezeru nevysvětluje.
6. **E6 – 3D ve 2D:** fixture s lampami, zahradou, hřištěm, loďkami; mapa před a po prvním 3D, večerní doběh masek a paměť. Android CLI zatím neumí `-Post3dDiag` a PC má masky vypnuté, takže E6 vyžaduje nejdřív doplnit CLI na Androidu; jinak je VI-C pravděpodobně prázdná a neimplementuje se (vyloučeny jsou i pozastavení masek a uvolnění paměti kvůli návratu do 3D).

## 7. Doporučené pořadí etap

1. **VI-B1** (E1, E2): **hotovo** (kap. 10), čeká na souhlas se sloučením. Doporučuji sloučit po ručním pohledu uživatele na hřiště a loďku po návratu do 2D.
2. **VI-B2** (E3, E4, případně šestý řádek): kouř a atlas, až po měření v produkčním režimu.
3. **E5 před VI-C/VI-E:** zjistit zdroj rozptylu P95; podle toho se rozhodne, zda zbývající překážka patří do rendereru (pak VI-C), nebo do dopravy (`traffic.advance` 13 ms/f na A7 stress) a `view.sync` (~6 ms/f), což **je mimo rozsah Maintenance VI** a chce vlastní etapu.
4. **VI-C**: jen položky z E6 s prokázanou cenou; nic z toho, co by zpomalilo návrat do 3D (pozastavení stínových masek, uvolnění paměti).
5. **VI-D**: pokud po VI-B vzniknou 3–4 kopie vzoru O1, zvážit **malý** sdílený pomocník (`skip_if_culled(node)` + skupina `redraw_after_cull`); jinak ne.
6. **VI-E**: ABBA proti `174523c` na A7 a Moto G73. Moto G73 nebylo v VI-A připojeno (potřebuje port bezdrátového ladění od uživatele).

## 8. Review a nezávislé kontroly

- Nezávislý statický review (Claude Sonnet 5.5 v Antigravity, bez shellu, jen čtení): potvrdil klíčová tvrzení o kódu (Smoke `_covered`, `_wait_indicator`, `RailCrossings`, `ViewMode._process` v MAP, `Cargo` čte `is_visible_in_tree`) a našel chyby, které jsou opravené v textu: nepravdivé „bez sond“ u `c9178a5`/`98eb8b0`, přehnaný podíl pickeru, nepodložená levnost vypnutého gate, tautologické „89–95 %“, nepodložené „74 %“, překlep revize. Nezkontroloval: shodu tabulek s celým JSON, párování `d_begin`/`d_end` ve 41 skriptech, shodu harness diffu.
- Moje ruční kontrola: souhrn `d_begin`/`d_end` ukázal rozdílné počty jen v 6 souborech (`main`, `rail_crossings`, `roads`, `track`, `vehicle_atlas`, `ground_shadows`), kde jde zřejmě o víc `return` cest; to je neověřený bod pro případné další použití sond, ne pro závěry audit uvedené v tabulce (hlavní kandidáty používají bezpečný obal `_run_process`).
- Nezávislý review této syntézy (DeepSeek V4.1 Flash Max, jen čtení; první pokus s V4 Pro skončil bez reportu): čísla (≥ 25 hodnot) sedí s tabulkami a kód sedí; nálezy (A7 odhad nepovažovat za strop, „vyvráceno“ jen pro průměr, přejmenování „3D sync/ctrl“, ochrana `sync_lamps()`/`set_process()` v E1, závislost E6 na `-Post3dDiag`, upřesnění PC/A7 čísel) jsou zapracované.

## 10. VI-B1: výsledky

Podrobně, s tabulkami ABBA a čítači: [maintenance-vi-b1-results.md](maintenance-vi-b1-results.md), fixtury a příkazy [maintenance-vi-b1-benchmarks.md](maintenance-vi-b1-benchmarks.md), metodické uzavření VI-A [maintenance-vi-b1-method-closure.md](maintenance-vi-b1-method-closure.md), potvrzení na A7 [maintenance-vi-b1-a7-confirm.md](maintenance-vi-b1-a7-confirm.md). Baseline A = `O1+O2` (stav před B1), B = s danou B1; A/B přes jedno APK a `-PerfFixes`. PC: RTX 4060, 41 běhů ze `307dfc0`, bez souběžných Godot procesů; A7: `9fedc13` + měřicí úpravy harnesse (od `b294e7b` v repozitáři), 32 běhů, 26–29,5 °C, redukovaná sada `map`/`near`/`cab`.

| Optimalizace | Mechanismus | Prokázaný efekt | Poznámka |
|---|---|---|---|
| **B1A hřiště** | `Playground._draw` ve 3D skončí brzy, skupina `playground_culled_draws` | diag S2 `near`: `draw:playground` 6 083 → 11 µs/f, `main_update` 15,6 → 8,0 ms; PC S2 `near` P50 18,6 → 10,8 ms; **A7 S2 `near` P50 78,1 → 42,5 ms, P95 88,3 → 56,1 ms** | `refresh()`, `step`, `sync_lamps`, `pose_children`, `set_process` beze změny (59 → 58 µs/f, 49 → 45 µs/f) |
| **B1B loďky** | `Boat._draw`, skupina `boat_culled_draws` | `draw:boat` 456 → 10 µs/f, `proc:boat` nezměněno; PC `boats_overview` P50 11,9 → 10,9 ms; A7 S3 `near` P50 45,1 → 40,9 ms, `main` 38,7 → 34,1 ms | simulace plavby, vlnky a pozice nedotčeny |
| **B1C přejezdy** | `RailFeature._draw` jen pro `kind == "crossing"` + `RailCrossings._draw` | ve 3D přeskočeno ≈ 860–1 180 kreseb/pohled; A7 S4 `main` −0,8 až −1,0 ms/f; PC většinou v šumu | `_process` (závory, světla, zvuk) beze změny; stav je při návratu okamžitě správný |
| **B1D odpočet** | `Train._draw_wait_indicator`, skupina `train_culled_indicators` | přeskočeno ≈ 655–944 kreseb/pohled; A7 S4 `main` −0,6 až −0,9 ms/f; v šumu u P95 | odpočet a odjezd běží dál (`waiting_seconds > 0`) |
| **Kombinovaně** | všechny B1 | A7 S2 `near` P50 78,2 → 40,0 ms (P95 91,3 → 52,6), S3 `near` P50 44,0 → 39,0 ms, S4 `near` P50 68,9 → 54,9 ms; **A7 `stress` jen −0,7 ms P50 (P95 `near` 42,9 → 41,0 ms)** | 2D mapa beze změny na PC i A7, switch_diag beze změny (A7 studený vstup ~1,63 s, teplý 3D→2D `set_mode` ~11,5 ms) |

Co z ceny zmizelo: u hřišť 99,8 % vlastní kresby (horní odhad, diagnostika s režií sond, jeden běh A a B), u loděk 97,8 %; simulace se na snímek nezpomalila (`traffic.advance` 3,6 → 2,5 ms/f, `train.process` 0,75 → 0,68 ms/f; ms/s roste jen proto, že se stihne 2× víc snímků). Počet zbytečných překreslení: ve 3D `drawn = 0` a `skipped` v řádu tisíců za běh, ve 2D `skipped = 0`.

**Důležitý závěr:** B1 odstraňuje prokázané zbytečné kreslení a hodně pomáhá světům s hřišti a loďkami, ale **A7 `stress` 3D zůstává nad 40 ms P95** (41–43 ms `near`/`cab`); zbytek je simulace, `view.sync` a rozptyl snímků (E5), tedy mimo B1. Aktivní 2D mapa na A7 ve světech S2/S4 je 68–82 ms (P50): to je cena 2D kresby hřišť a světa samotného, kterou B1 záměrně neřeší.

**Společný pomocník (rozhodnutí vedoucího):** nezavádět. Vzor O1 má teď šest míst po pěti řádcích, ale kdyby se zavedla třída s registrem skupin, ušetřilo by se jen ~6 řádků ve `view_mode.gd` a statické čítače by znovu ohrozily úklid skriptů při ukončení (to přesně řešilo umístění čítačů do RefCounted skriptů). Nit reviewera (názvy skupin jako konstanty) zůstává volitelný. Znovu zvážit u VI-B2 (kouř, atlas).

**Review (Claude Sonnet 5.5, jiná rodina než DeepSeek implementace):** produkční kód bez potvrzené chyby; nálezy k testům a skriptům (prázdný replay bez `await`, limit sady `view`, test po sobě nechával 3D, render srovnání jen pro hřiště, kanonizace `-PerfFixes`, rozdílné chování `-Scenario` na Androidu, vakuová kontrola v `view_test.gd`, ticho při neplatné kombinaci, `perf_fixes` u scénářů na Androidu) jsou opraveny. Druhé kolo čísel proti JSON: shodné; opravy dokumentu (PC P95 −1,76 ms, rozsahy čítačů, per-snímek simulace) provedeny.

**Neověřeno:** Moto G73; A7 `S1` a pohledy `driver`/`crowd`/`depot`/`parking`; A7 paměť (harness ji u scénářů neposílá); A7 čítače (APK z `9fedc13`; potvrzovací běh z `8136f7d` je ukazuje); render srovnání 2D po návratu běží jen ručně (`--cull-only`, okno), ne ve `Full`; plná ABBA série na opraveném harnessu; potvrzení, že 2D mapa na PC nezlepšila ani nezhoršila (jen „bez regrese“); chování nové kresby při změně `canvas_cull_mask` jinde než v `ViewMode.set_mode` (review: jediné místo zápisu).

## 9. Zbývající rizika a nesouvisející nálezy

- A7: jediné pásmo měření (`regular` 1×, diag 1×); výsledky nejsou ABBA. Per-skript čísla jsou horní odhad (režie sond).
- Fixture bez lamp, zahrad, hřišť, loděk, Vánoc; Android CLI neumí `-Post3dDiag`; PC má vypnuté malované a hybridní stíny.
- Smoke varianta B v `comparison.gd` se přepínala na `baseline`; tabulky VI-A a VI-B1 proto podhodnocují `Smoke._covered`. **Opraveno ve VI-B2** (`method_revision` `shared-view-controller-v6`).
- Nesouvisející: kolize `$switchDiag` v `tools/experiment-3d-android.ps1` (opravena v harnessu, závažnost nízká); `project.godot` má `config/version="0.22.1"` při vydání 0.32.0 (ověřit, zda verzi nastavuje až pipeline; závažnost nízká, mimo VI); PC špičky ~500 ms v `render_phase` při prvním pohledu (GPU/driver notebooku, dříve známé).

## 11. VI-B2: kouř, krajina, atlas – uzavřeno bez produkční změny

Stav: **dokončená diagnostická etapa, žádná optimalizace nepřijata.** Produkční kód (`scripts/`) je shodný se stavem po VI-B1 (`3946a08`; `git diff 3946a08 -- scripts/` je prázdný). Experimentální implementace (přepínače `B2B`, `K1DRAW`, `K1UPD`, `K1REBUILD`, test brány kouře, `tools/b2-smoke-contact-sheet.ps1`) je zachovaná jen v archivní větvi **`archive/vi-b2-experiments` @ `962b3aa`**. V `main` zůstává obecný benchmarkový harness: oprava použití produkční varianty kouře B v `comparison.gd` (`method_revision` `shared-view-controller-v6`), scénář S5 (obydlené domky, Vánoce, jedoucí lokomotivy; aktivita přes `world._smoke._live_clouds`), rozdělení dlouhých aktivit/metadat pro logcat Androidu.

Podrobně (výsledky zachovány, dokumenty mají nahoře poznámku o zamítnutí): [kouř](maintenance-vi-b2-smoke.md), [krajina a atlas](maintenance-vi-b2-landscape-atlas.md), [mobil G73](maintenance-vi-b2-mobile.md); JSON [kouř PC](benchmarks/maintenance-vi-b2-smoke-pc-2026-12-09.json), [krajina PC](benchmarks/maintenance-vi-b2-b-pc-2026-12-09.json), [G73](benchmarks/maintenance-vi-b2-mobile-g73-2026-12-09.json). Měřeno na PC (RTX 4060, 1280×720) a Moto G73; Galaxy Tab A7 nebyl připojen.

| Kandidát | Rozhodnutí uživatele | Důvod a naměřené |
|---|---|---|
| **B2-A kouř a pára (E3)** | **Zamítnuto**, nic nezapnuto, kód odstraněn | 2D `Smoke` stojí ve 3D ~0,63 ms/f na PC (`_process` 0,46 z toho `_covered` 0,28, `_draw` 0,17; horní odhad, 12 obydlených domků a 5 lokomotiv). PC A/B/C/D v rozptylu. G73 `near`: P95 A 29,57 → C 29,09 → D 28,68 ms, `main` −0,3 ms, `cab` v rozptylu; zisk jde z `_process`, ne z kresby. Přínos ≤ 1 ms neospravedlňuje další kód. Vizuální arch REF/A/C/D (2 s v 3D): 0 px změněných mimo kouř |
| **B2-B krajina (E4)** | **Zamítnuto definitivně**, produkční chování vráceno; další měření B2-B (A7 ani jiné zařízení) **není součástí VI-E** a kompromisní varianta s časovým rozpočtem se nepřipravuje | Příčina potvrzena (příprava 2D dlaždic po načtení, stavění, Undo a změně sezóny běžela i ve 3D; 3D `Landscape` nečte; dočasná práce, na A7 podle VI-A přetékala 0,40–1,71 ms/f), ale přínos plynulosti nebyl prokázán (PC a G73 v rozptylu) a první snímek po návratu do 2D byl po rozpracované frontě delší (PC studený restore 21,2 → 44,1 ms, sezóna 20,8 → 37,0, Undo 12,3 → 24,4) |
| **B2-C VehicleAtlas / RoadCar** | **Zamítnuto**, kód beze změny | Zbytečné `UPDATE_ONCE` ve 3D potvrzeny (0,039 ms/f PC; A7 0,24–0,26 ms/f z VI-A), PC ABBA hluboko v šumu, přínos neospravedlňuje složitost. `RoadCar._process` se nezkoumal ani neměnil |

**Produkční konfigurace G73 (frame guard zapnutý, měřeno před uzavřením):** `tablet` standardní pohledy P95 ≤ 30,9 ms (`stress`) a ≤ 29,2 (`regular`); `gameplay` `cab` 37,2–38,4 ms nad limitem 33,3 i s guardem; 2D pany (`2d_pan` 40,6–48,6, `overview_pan` 33,8–34,4) nad limitem. Nejde o regrese VI-B2.

**Společný pomocník O1 (rozhodnutí vedoucího):** nezavádět. Po VI-B2 nevznikla žádná další kopie vzoru O1, takže důvod pro pomocníka nepřibyl; VI-D se tím uzavírá bez implementace, dokud nevznikne skutečná potřeba.

**Review a testy:** první review (Claude Sonnet 5.5, jiná rodina než implementace) doporučilo slučit původní stav a zachytilo nepřesnost o prodloužení prvního snímku (opraveno v dokumentaci). Po uzavření: Full na finální revizi a review výsledného diffu viz závěrečný report; mobilní benchmarky a vizuální porovnání se neopakovaly.

**Co zůstává otevřené:** E5 ([návrh](maintenance-vi-e5-plan.md)) – atribuce nejpomalejších snímků na A7 (P50 32–36 ms vs P95 41–52 ms); VI-C jen podmíněně (fixtury s lampami, `-Post3dDiag` na Androidu); optimalizace aktivní 2D kresby hřišť; `traffic.advance`; `view.sync`; závěrečná mobilní ABBA ve VI-E (bez B2-B).

## 12. E5: atribuce pomalých snímků na A7

Podrobně: [výsledky](maintenance-vi-e5-results.md), [návrh](maintenance-vi-e5-plan.md); JSON [PC M0](benchmarks/maintenance-vi-e5-m0-pc-2026-12-09.json), [A7](benchmarks/maintenance-vi-e5-a7-2026-12-09.json). Harness jen v `experiments/` a `tools/` (profil `hitch_gameplay`, nové sloupce `HitchRecorder`, režim `-HitchNoProbes`, `tools/hitch-summary.ps1`); `scripts/` beze změny. Provedeno: M0 (PC), M1 (A7 SM-T500, `stress`, `near` a `cab`, 1×60 s, `-FrameGuard off`, 24–26 °C) a cílený kontrolní běh M1 bez sond. M2, M3 a opakování se nespouštěly.

| Zjištění | Jistota | Čísla |
|---|---|---|
| Sondy samy pomalé snímky výrazně nafukují; sondový P95 není plynulost | vysoká | PC: +2,43 ms `main_update`, +7,35 ms P95. A7 P95 se sondami 51,7 / 51,0 ms, **bez sond 42,9 / 42,9 ms** (`near` / `cab`); snímky > 50 ms 88/85 → 44/13 |
| Velká část pomalých snímků jsou **následky**: po snímku > 50 ms přejde doprava na 2 podkroky (`SLOW_FRAME_STEP` 1/20 s), `traffic.advance` se zdvojí a další snímek zůstane nad 50 ms | vysoká (mechanismus), střední (podíl) | se sondami 82 % / 67 % pomalých snímků následných, řetězy až 79 / 83 snímků; bez sond řetěz 37 (`near`, úvodní sekundy) a max. 5 (`cab`, ≥45 ms; 4 při >50 ms). Podkroky bez sond odvozené ze skutečné `traffic_delta_ms` (vzorec sedí 100 % na 261 pomalých snímcích s čítačem) |
| Úvodní transient po vstupu do 3D | střední | bez sond P95 0–5 s 61,5 / 55,0 ms, 5–10 s 59,0 / 42,8; **po 10 s P95 41,1 / 42,3 ms** a snímky ≥ 45 ms jen 0,4 / 0,5 %. Harness má jen 2 s zahřívání, takže P95 z dřívějších měření obsahuje část transientu |
| Ustálený stav nemá diskrétní záseky; mezera P50–P95 je plochý posun celé zátěže | střední | primární pomalé snímky bez sond převážně H5 (11/14, 20/23), render/čekání H4 3 + 3; jeden 105ms render/wait outlier (sondový běh) |
| Periodická operace, alokace nebo přestavby struktur nejsou příčinou | vysoká | H2 i H3 nulové v obou režimech; slabý shluk ~0,26 s v `cab` (ModelLOD) pod prahem; `builds` a počty objektů beze skoků |
| `controller.camera` / `model_lod` v `cab` | nízká | jen ze sondového běhu, 45–48ms snímky těsně nad prahem |

**Doporučení:** samostatná etapa „odstranění záseků“ nemá smysl, protože v ustáleném stavu diskrétní záseky nejsou. Na A7 `stress` 3D zbývá po 10 s P95 41–42 ms při limitu 40, tedy problém celkové zátěže snímku (`traffic.advance` medián ~10,5 ms se sondami, `view.sync`), který patří do už vedených samostatných úkolů (optimalizace `traffic.advance` a `view.sync`). Malý, levně ověřitelný kandidát pro takovou etapu (jen se samostatným schválením, mění simulaci): hystereze přechodu dopravy na 2 podkroky, aby jeden pomalý snímek nespouštěl řetěz; zisk by byl hlavně v úvodním transientu a po ojedinělých špičkách. Metodicky: měření plynulosti na A7 vyhodnocovat i bez prvních 10 s, nebo prodloužit zahřívání (změna harnesse, ne produkce). VI-C (3D ve 2D) E5 nepodporuje; zůstává podmíněná.

**VI-D uzavřena bez změny architektury:** ve VI-B2 ani E5 nevznikla další kopie vzoru O1; šest lokálních kopií z VI-B1 zůstává.

**Neověřeno:** opakování čistého běhu (jeden běh na pohled), M2 s produkčním guardem, M3 2D mapa, Moto G73, přesný podíl GPU na render/wait snímcích. Review: harness je jen diagnostický (`experiments/`, `tools/`), produkční kód beze změny; samostatné review se nedělalo, sada `view` prošla (2 079 kontrol).

**Uzavření E5 (schváleno uživatelem):** další diagnostika (M2, M3, opakování) se neprovádí. **Ustálený výkon A7 v 3D `stress` omezuje převážně celková zátěž snímku, ne jednotlivé záseky.** Optimalizace `traffic.advance`, `view.sync` a hystereze podkroků dopravy zůstávají samostatnými budoucími úkoly. Harness po nezávislém review (Claude Sonnet: přijmout po opravě; opraveno v `b688312`: pád Android skriptu pod StrictMode, prahy starých `hitch_world*`, výpočet řetězů, skutečná delta v režimu bez sond, klíč `hitch` jen u recorderu; Android cesta ověřena na A7 `5fe936f`). Pro dlouhodobou srovnatelnost zůstává výchozí metodika beze změny; nový volitelný parametr `-SteadyFromSeconds N` (PC i Android) přidá do souhrnu případu `steady` = P50/P95/P99/průměr/`main_update` ze snímků od N s; vyžaduje okno delší než N + 10 s (`-MeasureSeconds`).

## 13. VI-C: práce neaktivního 3D rendereru ve 2D – uzavřeno bez změny

Podrobně: [výsledky](maintenance-vi-c-results.md), JSON [benchmarks/maintenance-vi-c-2d-after-3d-2026-12-09.json](benchmarks/maintenance-vi-c-2d-after-3d-2026-12-09.json). S4 večer (6/6 lamp svítí; opravena chybějící večerní nastavení v `_run_switch_diag`), PC 2 běhy, A7 1 cílený běh (`-SwitchDiag`; Android CLI `-Post3dDiag` neumí). `scripts/` beze změny.

| Kandidát | PC | A7 | Závěr |
|---|---:|---:|---|
| `LampLighting._process` (ve 2D po 3D) | 0,005 ms/f | 0,019 ms/f | zanedbatelné |
| `StaticLampLight._process` | 0,0004 ms/f | 0,0012 ms/f | zanedbatelné |
| `FigureMove._process` | neběží | neběží | – |
| 2D mapa před 3D → po návratu (P50) | 21,8 → 22,8 ms | 69,1 → 63,4 ms | v šumu |
| Doběh stínových masek po večerním přepnutí ve 3D a návratu | PC je má vypnuté | 1 snímek, 135,6 ms (celkem 152,8 ms) | jednorázová večerní příprava; pozastavení VI-A vyloučilo kvůli návratu do 3D |
| Reset světa po 3D | 3D strom ~1 000 uzlů jako cache, video 133 MB | 149 MB | záměrná cache pro rychlý návrat do 3D (teplý 2D→3D 7,9 ms PC / 24 ms A7); počty objektů po resetu nerostou (PC 7 384 → 7 359), únik nepozorován |

Jistota: vysoká pro zanedbatelnost zbytkové práce (přímé časování + census uzlů), střední pro zobecnění (jeden A7 běh). Návrh optimalizace se nepředkládá: jediný měřitelný náklad (135 ms jednorázově u masek po večerním přepnutí ve 3D) by šel ušetřit jen za cenu starých masek nebo pomalejšího vstupu do 3D.

## 14. VI-E: závěrečné ověření

Podrobně: [výsledky](maintenance-vi-e-results.md), JSON [benchmarks/maintenance-vi-e-final-a7-2026-12-10.json](benchmarks/maintenance-vi-e-final-a7-2026-12-10.json). Jedno APK z `f4b07dc`, rameno A = `-PerfFixes O1+O2` (chování 0.32.0, protože jediný produkční rozdíl `174523c..main` je přepínatelná VI-B1), rameno B = produkce. Kauzální běhy `-FrameGuard off` se shodným rozlišením obou ramen, bez sond, okno 30 s na pohled a ustálená část od 10 s. Harness: `-MeasureSeconds` nově platí i pro profily `gameplay*` a scénáře (`tools/experiment-3d-android.ps1`, `experiments/view3d/tablet_entry.gd`), jinak by scénáře měřily jen 8 s.

Galaxy Tab A7 (SM-T500, 25,5–27,5 °C), 9 běhů: `stress` `map`/`near`/`cab` A→B, S2 `map`+`near` A, B a `near` B, A (ABBA pro `near`), S3 `near` A, B, S2 `near` produkce s guardem. **Moto G73 nebyl připojený (na začátku ani na konci), neměřen.** PC: Full v CI.

| Svět / pohled (A7) | P95 A → B | P95 ustáleně A → B | P50 A → B | `main_update` ustáleně A → B |
|---|---:|---:|---:|---:|
| `stress` `map` (2D) | 34,1 → 33,6 | 32,7 → 32,4 | 27,7 → 27,9 | 19,0 → 18,9 |
| `stress` `near` | 43,7 → 42,1 | 42,6 → 40,9 | 38,5 → 37,5 | 31,6 → 30,3 |
| `stress` `cab` | 48,8 → 44,2 | 43,7 → 41,7 | 38,4 → 37,2 | 32,0 → 30,7 |
| S2 (6 hřišť) `map` (2D) | 70,5 → 70,7 | 58,8 → 60,3 | 28,3 → 28,8 | 21,1 → 21,4 |
| S2 `near` (2 + 2 běhy) | 81,9 → 48,9 | 72,2 → 42,1 | 41,1 → 38,6 | 35,2 → 31,4 |
| S3 (4 loďky) `near` | 56,6 → 43,5 | 44,4 → 41,5 | 40,6 → 38,5 | 33,7 → 31,3 |
| S2 `near` produkce, guard on (896×538) | – → 44,7 | – → 42,0 | – → 38,3 | – → 31,0 |

Aktivita ověřena v každém běhu: S2 6 aktivních hřišť (houpačka ~30 rad, kolotoč ~21,6 rad), S3 4 loďky ujely 2 385 jednotek, `stress` 32 aut a 5 vlaků v pohybu (auta 47–51 tis., vlaky 9,6–9,9 tis. jednotek za 30 s). Video paměť S2/S3 129–140 MB, přírůstek ≤ 0,4 MB za 30 s, mezi rameny bez rozdílu (`stress` profil paměť neposílá; `MEMORY_STATIC` je na Androidu 0). Nejhorší snímek: `near` A 123–126 ms, B 84–87 ms; `map` 203–238 ms v obou ramenech (studený vstup do pohledu, mimo ustálenou část).

**Závěr: bez regrese.** Žádný pohled není v B horší mimo rozptyl (největší +1,5 ms P95 ustáleně na 2D mapě S2, šum). Opakování nebylo potřeba.

## 15. Závěrečné shrnutí

**Celkový přínos proti 0.32.0.** Maintenance VI odstranila prokázané zbytečné kreslení 2D vrstvy ve 3D (VI-B1: hřiště, loďky, přejezdy, odpočet vlaku). Přínos se soustředí do 3D světů s hřišti a loďkami, kde mizí ocas pomalých snímků. Obyčejný provoz se zlepšil jen málo a 2D se nezměnilo. Na A7 (VI-E):

- **Svět s hřišti (S2), 3D `near`:**
  - P95 81,9 → 48,9 ms, ustáleně 72,2 → 42,1 ms;
  - `main_update` −3,8 ms;
  - v dřívějším měření VI-B1 s fixturou `regular` P50 78 → 40 ms.
- **Svět s loďkami (S3), 3D `near`:** P95 56,6 → 43,5 ms, ustáleně 44,4 → 41,5 ms.
- **Hustý provoz bez hřišť (`stress`), 3D:**
  - `near` P95 −1,6 ms (42,1 ms), `cab` −4,5 ms (44,2 ms);
  - ustáleně 40,9 a 41,7 ms, tedy stále těsně nad limitem 40 ms.
- **Večerní svět s přejezdy (S4, z VI-B1):** P50 `near` 68,9 → 54,9 ms. Ve VI-E se neměřil.
- **Aktivní 2D mapa:** beze změny (`stress` 33,6 ms, S2 70,7 ms P95). Na 2D kresbu VI-B1 nesahá. Vysoký P95 2D mapy ve světech s hřišti je cena jejich 2D kresby, která běží každý snímek, a zůstává jako samostatný úkol.

**Testy a CI.**
- CI na každém sloučení zelené (`Full` + upload worker):
  - VI-B2 `78c263a`;
  - E5 + VI-C `f4b07dc`: `Full` 7 298 kontrol, 0 selhaných sad.
- Lokálně se `Full` při zeleném CI neopakoval.
- `scripts/` a `tests/` jsou od `3946a08` (VI-B1) beze změny. Sloučení VI-E mění jen harness v `experiments/` a `tools/` a dokumentaci.

**Zamítnuté optimalizace.** Všechny jsou archivované v `archive/vi-b2-experiments` @ `962b3aa`, výsledky jsou v kap. 11.
- **B2-A kouř (K1\*):**
  - 2D kouř stojí ve 3D ~0,63 ms/f na PC;
  - A/B na PC i G73 bylo v rozptylu (G73 `near` P95 −0,9 ms);
  - přínos ≤ 1 ms neospravedlňuje další kód.
- **B2-B `Landscape._prepare_pending`:**
  - přínos plynulosti nebyl prokázán (PC a G73 v rozptylu);
  - první snímek po návratu do 2D se prodloužil (PC 21 → 44 ms);
  - zamítnuto definitivně.
- **B2-C VehicleAtlas/RoadCar:**
  - zbytečné `UPDATE_ONCE` byly potvrzeny, ale stojí jen 0,04 ms/f na PC a ~0,25 ms/f na A7;
  - PC ABBA hluboko v šumu.
- **VI-C (zbytková práce 3D ve 2D):**
  - lampy jsou zanedbatelné (< 0,02 ms/f);
  - jediná měřitelná položka je jednorázová příprava stínových masek (135 ms po večerním přepnutí). Šetřit by se dala jen za cenu starých masek nebo pomalejšího vstupu do 3D.
- **VI-D (společný pomocník O1):** nezavedeno, protože by ušetřil málo a ohrozil úklid statických čítačů.

**Zbývající výkonnostní limity.**
- **A7 3D `stress` `near`/`cab`:**
  - P95 42–44 ms, ustáleně 41–42 ms (limit 40 ms);
  - je to celková zátěž snímku, ne diskrétní záseky (E5): simulace dopravy a `view.sync`;
  - po pomalém snímku navíc vzniká řetěz dvou podkroků dopravy.
- **A7 S2 `near` a S3 `near`:** P95 43–49 ms, ustáleně 41,5–42,1 ms, tedy blízko limitu.
- **A7 2D mapa ve světě se šesti hřišti:** P95 ~70 ms.
- **Produkční frame guard** (896×538) v S2 `near` P95 skoro nezlepší (44,7 ms), protože limit dává CPU, ne rozlišení.
- **Navazující samostatné úkoly** (v [PLAN.md](../PLAN.md), nezačaté):
  - optimalizace kresby aktivních hřišť ve 2D;
  - `traffic.advance`;
  - `view.sync`;
  - hystereze podkroků dopravy.

**Neověřená rizika.**
- **Moto G73:**
  - ve VI-E nebyl připojený, takže finální A/B a limit 33,3 ms nejsou ověřené;
  - poslední údaje jsou z VI-B2 (stejný produkční kód, guard zapnutý):
    - `gameplay` `cab` 37,2–38,4 ms je nad limitem;
    - 2D pan 34–49 ms je nad limitem;
    - standardní pohledy `tablet` ≤ 31 ms jsou v limitu.
- **Opakování běhů:**
  - `stress` A/B jen jednou v pořadí A→B;
  - S3 jen A/B;
  - ABBA má jen S2 `near`.
- **Nezměřené na A7:** pohledy `driver`, `crowd`, `depot`, `parking`, scénáře S1 a S4 a fixtura `regular`.
- **Vizuální ověření návratu do 2D:**
  - ruční render srovnání 2D po návratu (`--cull-only`) není v `Full`;
  - korektnost hlídají čítače v sadě `view` a deterministická kontaktní mapa.
- **Kreslení hlídané přes `canvas_cull_mask`:** předpokládá jediné místo zápisu masky (`ViewMode.set_mode`). Budoucí kód, který masku změní jinde, musí volat `redraw_after_cull`.
