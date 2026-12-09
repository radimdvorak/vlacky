# Maintenance VI – oddělení 2D a 3D vykreslování

Stav: **VI-A (audit a profilování) hotovo, čeká na schválení.** VI-B až VI-E nezahájeno. Žádná produkční změna kódu, `main`, verze ani tagy se nezměnily.

## 1. Výchozí revize a větve

- Referenční produkční revize: **`174523c`** (`docs(changelog): release 0.32.0`). Vydávací workflow „Vydání z changelogu“ doběhl úspěšně (podepsání a publikace `success`); na `main` nepřibyl další commit. `gh release list` v tomto repozitáři ale vrací prázdný seznam, místo zveřejnění jsem neověřoval.
- `maintenance/vi-a-rendering-audit`: audit, harness (bez sond), dokumentace, JSON z PC a A7. **Toto je větev k pushi.**
- `maintenance/vi-a-diag-probes` @ `5e54db9`: totéž plus dočasné per-skriptové sondy (`DO NOT MERGE`, jen pro opakování diagnostiky). Pracovní SHA sond `53898ca`/`6c565ab` = zde `c6f1d6f`/`5e54db9`.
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

1. **VI-B1** (E1, E2): hřiště, loďky, přejezdy, odpočet; samostatné commity s měřením každého. Testy: přepínání 2D/3D za běhu, vzhled při návratu (stav závor, bublina), determinismus replay.
2. **VI-B2** (E3, E4, případně šestý řádek): kouř a atlas, až po měření v produkčním režimu.
3. **E5 před VI-C/VI-E:** zjistit zdroj rozptylu P95; podle toho se rozhodne, zda zbývající překážka patří do rendereru (pak VI-C), nebo do dopravy (`traffic.advance` 13 ms/f na A7 stress) a `view.sync` (~6 ms/f), což **je mimo rozsah Maintenance VI** a chce vlastní etapu.
4. **VI-C**: jen položky z E6 s prokázanou cenou; nic z toho, co by zpomalilo návrat do 3D (pozastavení stínových masek, uvolnění paměti).
5. **VI-D**: pokud po VI-B vzniknou 3–4 kopie vzoru O1, zvážit **malý** sdílený pomocník (`skip_if_culled(node)` + skupina `redraw_after_cull`); jinak ne.
6. **VI-E**: ABBA proti `174523c` na A7 a Moto G73. Moto G73 nebylo v VI-A připojeno (potřebuje port bezdrátového ladění od uživatele).

## 8. Review a nezávislé kontroly

- Nezávislý statický review (Claude Sonnet 5.5 v Antigravity, bez shellu, jen čtení): potvrdil klíčová tvrzení o kódu (Smoke `_covered`, `_wait_indicator`, `RailCrossings`, `ViewMode._process` v MAP, `Cargo` čte `is_visible_in_tree`) a našel chyby, které jsou opravené v textu: nepravdivé „bez sond“ u `c9178a5`/`98eb8b0`, přehnaný podíl pickeru, nepodložená levnost vypnutého gate, tautologické „89–95 %“, nepodložené „74 %“, překlep revize. Nezkontroloval: shodu tabulek s celým JSON, párování `d_begin`/`d_end` ve 41 skriptech, shodu harness diffu.
- Moje ruční kontrola: souhrn `d_begin`/`d_end` ukázal rozdílné počty jen v 6 souborech (`main`, `rail_crossings`, `roads`, `track`, `vehicle_atlas`, `ground_shadows`), kde jde zřejmě o víc `return` cest; to je neověřený bod pro případné další použití sond, ne pro závěry audit uvedené v tabulce (hlavní kandidáty používají bezpečný obal `_run_process`).
- Nezávislý review této syntézy (DeepSeek V4.1 Flash Max, jen čtení; první pokus s V4 Pro skončil bez reportu): čísla (≥ 25 hodnot) sedí s tabulkami a kód sedí; nálezy (A7 odhad nepovažovat za strop, „vyvráceno“ jen pro průměr, přejmenování „3D sync/ctrl“, ochrana `sync_lamps()`/`set_process()` v E1, závislost E6 na `-Post3dDiag`, upřesnění PC/A7 čísel) jsou zapracované.

## 9. Zbývající rizika a nesouvisející nálezy

- A7: jediné pásmo měření (`regular` 1×, diag 1×); výsledky nejsou ABBA. Per-skript čísla jsou horní odhad (režie sond).
- Fixture bez lamp, zahrad, hřišť, loděk, Vánoc; Android CLI neumí `-Post3dDiag`; PC má vypnuté malované a hybridní stíny.
- Smoke varianta B v `comparison.gd` se přepíná na `baseline` (řádek 851); tabulky bez B podhodnocují `Smoke._covered`.
- Nesouvisející: kolize `$switchDiag` v `tools/experiment-3d-android.ps1` (opravena v harnessu, závažnost nízká); `project.godot` má `config/version="0.22.1"` při vydání 0.32.0 (ověřit, zda verzi nastavuje až pipeline; závažnost nízká, mimo VI); PC špičky ~500 ms v `render_phase` při prvním pohledu (GPU/driver notebooku, dříve známé).
