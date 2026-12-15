# Maintenance VIII-A – statický audit a baseline

- **Výchozí revize:** `6057a3ea47e11f5bdda260c822911f5cfcfff55c` (ověřeno `git rev-parse HEAD`)
- **Větev:** `maintenance/viii-a-audit-baseline`; měření testů sloučeno z větve `maintenance/viii-a-test-baseline` (`2f56e38`, merge `be33c667`)
- **Datum:** 2026-12-15
- **Strojová data:** [statický audit](benchmarks/maintenance-viii-a-static-2026-12-15.json) · [měření testů](benchmarks/maintenance-viii-a-testing-2026-12-15.json)

## Shrnutí pro uživatele

Architektura se od Maintenance V v základech nezhoršila: preload cykly dál nejsou žádné a produkční privátní řetězy jsou jen 2. Nový dluh je v Planetáriu, kde `SkyExplorer` sahá do privátních polí `ViewMode`. Povinné AI instrukce narostly z 20 105 B na **31 723 B pro vedoucího** a **10 065 B pro pracovníka**; chyba není v nových pravidlech, ale v připisování zkušeností každé etapy do normativního dokumentu (append-only). Rozpor Neon vs. Sol je rozhodnutý: výchozí vedoucí je Neon Medium (potvrzeno uživatelem v zadání VIII-A), obě „Sol je výchozí“ věty jsou zastaralý pozůstatek benchmarku. Plné testy na výchozí revizi trvají 130,8 s při 3 workerech a 116,8 s při 4; zeď určuje sada `view` (87 s, 64 % kontrol Full), protože startuje až v 43,5 s. Nový worktree je připravený asi za 29 s. `results.json` nemá commit ani dirty flag, takže vedoucí provenienci všeho ověřuje ručně. `-ReuseInstalled` neověřuje, že měří to APK, které běh žádá. Úlohy T1 i T2 zůstávají použitelné (u T2 po aktualizaci fixture), T5 je nová malá oprava vstupu; jejich piloty běží souběžně.

## Metodika

- **Verze:** repozitář nemá git tagy (ověřeno lokálně i `ls-remote`). Místo nich release commity: 0.30.0 = `4bca66f8`, 0.31.0 = `57a4ff53`, 0.36.0 = `64907429`, 0.41.0 = `6057a3ea`.
- **Povinné instrukce vedoucího:** `AGENTS.md` + `CLAUDE.md` + `work/ai-workflow.md` v bajtech na disku (původní definice [work/maintenance-ii.md](maintenance-ii.md) §2, [work/maintenance-v.md](maintenance-v.md):18-21; rekonstrukce přesně vrací historických 20 105 B). **Povinné pro pracovníka:** `AGENTS.md` + „pravidla předání“ z `work/ai-workflow.md`, která pracovníkovi ukládá `AGENTS.md:5` — §2 body 7–8 (jedna větev; obsah předání), §3.7 (zadání, podklady, izolace) a jádro §3.8 bez zkušeností (převzetí a review). Bajty nejsou tokeny; spotřebu určuje prompt cache klienta.
- **Statický audit (A1/A2/A4/A5):** jen čtení, `git log` a skripty z `%TEMP%\vlacky-viii-audit*.py`. Graf závislostí z `preload`/`load` (`class_name` je 0× v projektu), privátní přístupy regexem nad kódem bez komentářů a řetězců.
- **Měření testů (A3):** vlákno `maintenance/viii-a-test-baseline` na téže revizi 6057a3e, přísně sekvenčně, bez souběžné CPU zátěže, profily přes `tests/run.ps1`, časy z `results.json`. Podrobnosti v oddílu A3. Godot přitom souborěžně nepouštěl statický audit, aby měření nezkreslil.

## Baseline metriky

### Instrukce: dvě metriky

| Metrika | 0.31.0 | 0.41.0 (6057a3e) |
|---|---:|---:|
| **Povinné pro vedoucího** (AGENTS+CLAUDE+ai-workflow) | 20 105 B | **31 723 B** (7 734 + 524 + 23 465) |
| **Povinné pro pracovníka** (AGENTS + pravidla předání) | — (nezavedené) | **10 065 B** (7 734 + 374 + 1 434 + 523) |
| `ARCHITECTURE.md` (podmíněně pro obě role) | 10 361 B | 23 146 B |

Pracovnická metrika je ze 77 % samotné `AGENTS.md`; její úspora tedy záleží hlavně na zkrácení `AGENTS.md`, zatímco vedoucího tíží historie v `work/ai-workflow.md` (Sky II+IV asi 3 472 B, stavy předplatných a kvót asi 3 171 B, duplicitní tabulka a odrážky rolí). Cesta k ≤ 22 000 B pro vedoucího je rozepsána v A2; odhad po krocích vychází na asi **21 500 B** a pro pracovníka na asi **9 300 B**.

### Růst klíčových souborů a churn

| Soubor | 0.31.0 | 0.41.0 | Změna |
|---|---:|---:|---:|
| `scripts/main.gd` | 6 506 L | 7 680 L / 328 801 B | +18 % |
| `scripts/view3d/world_view.gd` | 2 516 L | 4 130 L | +64 % |
| `scripts/view3d/view_mode.gd` | 1 106 L | 1 589 L | +44 % |
| `scripts/road_traffic.gd` | 2 487 L | 2 523 L | +1 % |
| `scripts/figure_walks.gd` | 625 L | 957 L | +53 % |
| `scripts/world_state.gd` | 556 L | 678 L | +22 % |

Planetárium vzniklo celé mezi 0.36.0 a 0.41.0 (`sky_explorer.gd` 1 436 L, `sky_telescope.gd` 1 830 L, `constellation_layer.gd` 1 638 L). Od 0.31.0: 454 commitů, nejčastěji měněné `tests/view_test.gd` (68), `scripts/view3d/world_view.gd` (65), `scripts/main.gd` (39). `scripts/` má 174 souborů, asi 77 000 řádků. Typická malá oprava zasáhne 2–4 soubory (diff 4–12 kB), ale agent otevírá celé velké soubory.

### Závislosti a privátní přístupy

- **Preload graf:** 243 souborů, 867 hran, **0 cyklů**; jediná samoodkazující hrana `scripts/view3d/animal_model.gd:119`. Fan-out `scripts/main.gd` 80 preloadů.
- **`world._*`:** 1 136 v `scripts/` (48 souborů; nejvíc `scripts/world_store.gd` 123, `scripts/road_traffic.gd` 118), 2 180 v `tests/`. Obecné `._*` v `scripts/`: 1 593 výskytů, 235 volání.
- **Řetězy `world._a._b`:** 70 celkem, v produkci jen 2 (`scripts/view3d/sky_explorer.gd:368`, `:454`).
- **`static var` ve `scripts/view3d/`:** 11 cache proměnných, žádný globální přepínač (drží je instanční `RenderOptions`).

### Časy testů a importu (z měřicí větve)

Měřeno sekvenčně na 6057a3e, Windows PC, PowerShell 5.1, Godot 4.7.2.stable přes `GODOT_CONSOLE`, zahřátá importní cache (studený import zvlášť). Všech 8 běhů profilů prošlo (0 selhání, 0 timeoutů); Full dává přesně 16 595 kontrol jako finální ověření 0.41.0 v [work/astronomical-sky.md](astronomical-sky.md), pokrytí je totožné.

| Příprava / import | Čas |
|---|---:|
| Studený import (bez `.godot`) | 24,6 s |
| Zahřátý import (opakování) | 9,4 s |
| `git worktree add` | 1,2 s |
| První import v novém worktree | 27,6 s |
| Worktree add → spustitelný test | 28,7 s |
| … → první sada `zoom` PASS (94 kontrol, `-Jobs 1`) | 40,6 s |

| Profil | Zeď | Kontrol | Určuje zeď |
|---|---:|---:|---|
| Full (3 workery) | 130,8 s | 16 595 | `view` 87,2 s (10 602 kontrol, 64 %) |
| Play | 65,4 s | 3 721 | `play_traffic` 65,3 s |
| UI | 82,5 s | 11 911 | `view` 82,4 s |
| Quick | 33,4 s | 1 998 | `building` 27,4 s |
| Saving | 23,0 s | 521 | `world_store` 22,9 s |
| Navigation | 16,6 s | 426 | `world_input` 16,6 s |
| Railway | 6,5 s | 251 | `erasing` 6,5 s |
| Cargo | 4,6 s | 97 | `station_placement` 4,5 s |

Kritická cesta Full: součet sad 373,7 s, ideál při 3 workerech 124,6 s, využití workerů 95,2 %. Ztráta není v nečinnosti, ale v pořadí: `view` je v profilu až 5., startuje v 43,5 s, a 43,5 + 87,2 = 130,7 s určuje konec. Model fronty podle runneru vrací 130,72 s proti naměřeným 130,8 s.

| Běh Full | Zeď | `view` | Poznámka |
|---|---:|---:|---|
| 3 workery, 1. běh | 130,8 s | 87,2 s | — |
| 3 workery, 2. běh | 129,2 s (−1,2 %) | 86,1 s (−1,3 %) | rozptyl měření níže |
| 4 workery | 116,8 s (−10,7 %) | 86,8 s (−0,5 %) | nejmenší rezerva timeoutu `world_store` 47 % |
| LPT řazení (model) | 124,8 s @3 (−4,6 %); 99,1 s @4 (−24,2 %) | — | z naměřených časů sad |

Pět workerů runner odmítne (`tests/run.ps1:8`, `ValidateRange(1, 4)`). Při 3 workerech zeď stojí na celkové práci, takže pomáhá jen rychlejší práce sad; při 4 pomáhá i LPT. Rozsekání `view` Full při 3–4 workerech nezrychlí (součet práce se nemění, přibude režie), ale výrazně zrychlí cílené běhy. Podrobný rozbor viz A3.

## A1 – Architektonické nálezy

| Oblast | Po Maintenance V | Na 0.41.0 | Verdikt |
|---|---|---|---|
| Preload cykly | 0 | 0 | Drží |
| Přesahy `world._a._b` v produkci | 6 | 2 | Lepší |
| `world._*` v `scripts/` | 1 054 / 47 (`ARCHITECTURE.md:18`) | 1 136 / 48 | Mírný nárůst; číslo v dokumentu zastaralé |
| Globální přepínače 3D | 0 | 0 přepínačů, 11 `static var` cache | Drží pro přepínače |
| `scripts/entity_state.gd` | nový modul | 248 L, pole dne přes něj | Drží, používán |
| ViewMode ↔ Explorer | neexistovalo | obousměrné privátní přístupy, ruční snapshot | Nový dluh (Etapa IV) |

**Odpovědnosti.** `scripts/main.gd` (7 680 L, 340 funkcí) je composition root a zároveň vstup, stavění, ukládání, historie, sezóny, audio a fasáda `request_*` (od `scripts/main.gd:7407`). Mapa v `ARCHITECTURE.md:52-67` už nesedí: tvrdí 6 754 řádků a rozsahy posunuté asi o 900 řádků (`_ready` skutečně 525, `_process` 937, `_draw` 7310). `scripts/view3d/world_view.gd` (4 130 L) nese materiály, přestavbu, sync, oblohu, pózy kabiny i materiály chůze. `scripts/view3d/view_mode.gd` (1 589 L) vlastní přechody režimů, kameru, HUD, panel prostředí a frame guard. `scripts/road_traffic.gd` je od 0.31.0 skoro stejný. `scripts/astronomy/` je čistý statický model bez `Node` — nejlépe testovatelná část.

**Přechody a kamera.** Přechod MAP/3D vlastní `ViewMode.set_mode` (`scripts/view3d/view_mode.gd:365-428`): při přípravě odkládá do `_pending` (`:371-374`), první vstup staví přes `_prepare` s `await` (`:436-463`), návrat obnoví 2D kameru z `_view_before` (`:416-419`). Pozorování není režim `ViewMode`: `SkyExplorer.enter` (`scripts/view3d/sky_explorer.gd:336-404`) ručně uloží 16 polí a `exit` je píše přímo do `_vm.*` (`scripts/view3d/sky_explorer.gd:440-457`), včetně `_vm.mode` bez `changed.emit` (posílá ho `set_mode` na `scripts/view3d/view_mode.gd:428`). FOV se obnovuje vždy i při `exit(false)` (`scripts/view3d/sky_explorer.gd:437-438`). Každé nové pole kamery se musí přidat i do snapshotu, jinak se tiše ztratí. Dalekohled přidává třetí úroveň (západ planety, `scripts/view3d/sky_telescope.gd:326`, `:356`; Zpět po úrovních `scripts/view3d/sky_explorer.gd:664`). Vstup v pozorování spotřebovává `SkyExplorer.handle_input` (`scripts/view3d/sky_explorer.gd:545`).

**Asynchronní načítání.** Vzory jsou opatrné: nejvýš jeden `load_threaded_request` (`scripts/view3d/constellation_layer.gd:381`), výsledek jen pro stále zobrazený záznam (`_poll_art_load`, `:393-403`), při skrytí doběhne přes `_drain_art_load` (`:452-458`); obdobně `scripts/sky_voice.gd:154`, `scripts/soundscape.gd:528-538`. Slabina: `_finish_art_load` (`scripts/view3d/constellation_layer.gd:408-416`) při nedokončeném vlákně blokuje přes `load_threaded_get`.

**Duplicity.** (1) `_zebra_ok`: pro mezery přes šev umí (`scripts/walkway_crossings.gd:257`, `:274`), vzorkování ne (`:251` pořád `clampf`); `_road_tangent` (`:1150-1159`) používá `fposmod` — to je úloha T1. (2) Shader + `standard` fallback pro každou oblohovou vrstvu — záměrná cena za PowerVR, ale každá funkce se platí dvakrát. (3) 38 jednorázových capture sond v `tools/*.gd`. (4) HUD kabiny (`Control`) vs. kreslený overlay pozorování není duplicita ke sloučení.

**Testovatelnost.** Data vlastní `WorldState`, pohledy čtou DTO a mění hru přes `Main.request_*`. V ovládání ale `ViewMode`/`SkyExplorer`/`SkyTelescope` vzájemně obcházejí privátní pole (přes 100 výskytů `._*` mimo `world._*`). Doprava, přechody a dalekohled jdou ověřit jen integrovaně přes celý `Main`, proto je `tests/view_test.gd` nejčastěji měněný soubor.

### Návrhy refaktoringů (etapa VIII-C, kromě C2)

| # | Změna | Soubory | Riziko | Ověření |
|---|---|---|---|---|
| C1 | Snapshot/restore API kamery ve `ViewMode`; konec zápisů `SkyExplorer` do `_vm.*`; obnova s `changed` | `scripts/view3d/view_mode.gd`, `scripts/view3d/sky_explorer.gd` | Střední | sada `view`, test obnovy módu/FOV, ruční A/B na tabletu |
| C3 | Odstranit samoload v `scripts/view3d/animal_model.gd:119` | `scripts/view3d/animal_model.gd` | Nízké | `character_lod_checks` |
| C4 | Neblokující předání ilustrací, až po měření záseku | `scripts/view3d/constellation_layer.gd:408-416` | Nízké–střední | měření na zařízení + `astronomy_checks` |

(C2 — oprava mapy a čísel v `ARCHITECTURE.md` — je přesunut do VIII-B, viz tam.) Plošné dělení velkých composition rootů nenavrhuji.

## A2 – AI Context & Workflow Audit

**Nález: výchozí vedoucí je Neon Medium (rozhodnuto uživatelem).** Zadání VIII-A znění strategie potvrzuje: Neon (vedoucí) + Ember (pracovník) + Sol Medium (reviewer). Věty „Sol Medium je výchozí vedoucí“ (`work/ai-workflow.md:70`) a „Sol Medium je výchozí i pro běžnou koordinaci“ (`work/ai-workflow.md:46`) jsou zastaralý pozůstatek benchmarku kolotoče z 12.–13. 12. 2026 — jediný běh na model, který se sám označuje za neprůkazný ([work/ai-leader-benchmark.md](ai-leader-benchmark.md):19). VIII-B obě věty odstraní a výsledek benchmarku přesune do historie. Zbytek dokumentu (`AGENTS.md:33`, §1, tabulka, §3.1 `work/ai-workflow.md:69`) s Neonem souhlasí, primární reviewer Sol Medium je konzistentní všude.

**Duplicity a historická zátěž.** Tabulka rolí (`work/ai-workflow.md:26-40`) kopíruje odrážky §1 — má zůstat tabulka (nese sdílení kvót pro §3.4) a odrážky se zruší. Výchozí sestava, delegování a review jsou přitom vždy v `AGENTS.md` i v `work/ai-workflow.md` zároveň; pro pracovníka z toho plyne, že `AGENTS.md` (7 734 B) tvoří 77 % jeho povinného kontextu. Vzory jednoho zdroje už fungují u testů (`AGENTS.md:45-52` → `docs/dev/testing.md`) a Androidu (`AGENTS.md:54-58` → `docs/dev/android-perf.md`). §3.8 zkušenosti Sky II a IV (asi 3 472 B) čte každý vedoucí před každým úkolem; §3.3–§3.6 (asi 3 171 B) se mění s předplatnými a potřebuje je jen volba modelu. OpenCode Go končí **17. 12. 2026** (`work/ai-workflow.md:87`) — dva dny po výchozí revizi; řádky DeepSeek v tabulce §1 a §3.2 se bez úpravy stanou mrtvými, ale stále načítanými instrukcemi.

**Cesta k ≤ 22 000 B pro vedoucího** (úspory změřené ze skutečných rozsahů, poslední tři řádky odhad zkrácení textu):

| Krok | Úspora | Zbývá |
|---|---:|---:|
| Start (6057a3e) | — | 31 723 B |
| §1: zrušit odrážky rolí, zůstává tabulka | −573 B | 31 150 B |
| Odrážka o kolotoči + věta o Sol defaultu → historie | −314 B | 30 836 B |
| §3.8 příběhy Sky II+IV → historie (normativní věty zůstávají) | −3 472 B | 27 364 B |
| §3.3 stavy předplatných pryč | −1 139 B | 26 225 B |
| §3.5 detaily kvót Antigravity pryč | −837 B | 25 388 B |
| §3.6 fallback tabulka → 3 principy | −900 B | 24 488 B |
| §2.5 PC rozlišení → `android-perf.md` | −684 B | 23 804 B |
| DeepSeek řádky tabulky §1 (až skončí OpenCode Go) | −338 B | 23 466 B |
| Odhad: zkrácení §3.2/§3.4/§3.9/§3.1 a věty sestavy v `AGENTS.md` | −1 950 B | **asi 21 500 B** |

Pracovník po stejných krocích: asi 10 065 B → **asi 9 300 B** (jen zkrácení `AGENTS.md`); větší úspora pro pracovníka by vyžadovala zásah do `AGENTS.md` nad dosavadní rámec a patří k rozhodnutí ve VIII-B. Obsahově se nestěhuje žádné tvrdé pravidlo: delegování sdílené simulace, souhlas uživatele, izolace worktree, `-KeepInstalled`, zákaz `user://` a dokončovací podmínka zůstávají doslovně. Do historie (`work/ai-workflow-history.md`) jdou plné příběhy Sky II/IV, benchmark kolotoče a stavy předplatných; v jádru zůstávají normativní věty: měřitelná akceptační kritéria, hotovo = commitnutý strom + doběhlé testy se sebezodpovědností vedoucího ověřit stav, po dvou neúspěšných iteracích změna postupu/eskalace (u geometrie včas), průběžné rendery u vizuálních úkolů a hledání souběhů async načítání po výkonnostních změnách. Eskalační hranice 3 (Sky II) vs. 2 (Sky IV) se sjednotí na jednu větu; u výjimky „vedoucí implementuje sám“ (`work/ai-workflow.md:44`) se „o review rozhodne podle bodu 3“ přepíše na explicitní zajištění review u netriviální změny.

## A3 – Testing Productivity Baseline

Měřeno na 6057a3e sekvenčně, profily přes `tests/run.ps1`, časy z `results.json`; každý profil jednou, Full navíc opakovaně (rozptyl zdi −1,2 %). Součet časů sad Full je 373,7 s; ideální dolní hranice při 3 workerech 124,6 s, naměřeno 130,8 s (využití 95,2 %). `view` startuje až po `play_roads` v 43,5 s a její konec určuje zeď; samotné přesunutí `view` na první místo zeď nezlepší (model 133,2 s), pomáhá až plné sestupné řazení podle naměřených délek (LPT). Interakce: při 3 workerech zeď stojí na celkové práci (LPT −4,6 %, rozsekání `view` nepomůže); při 4 workerech je naměřeno 116,8 s (−10,7 %) a LPT model dává 99,1 s (−24,2 %); při 5 workerech by zeď byla přesně čas `view`, ale runner nad 4 workery odmítne (`tests/run.ps1:8`). Doporučení: 3 workery ponechat pro běžnou souběžnou práci, 4 workery pro samostatné plné běhy na volném stroji; rezerva timeoutů při 4 workerech zůstává nad dvojnásobkem na nejhorší sadě (`world_store` 47 % limitu). Komentář v `tests/run.ps1:19-20` („nejdelší sady startují první“) pro `view` neplatí — je v pořadí pátá.

Sada `view` (`tests/view_test.gd`, 6 806 řádků, 82–87 s, 10 602 kontrol) je monolit nad jedním sdíleným světem (`_run()` v `tests/view_test.gd:31-428`) a netiskne časy skupin, takže rozpad času na oblasti dnes změřit nejde; každá nová sada navíc zaplatí asi 4–6 s režie startu (proxy: `--garden-only` 31 kontrol za 6,1 s). Profil **Astronomy** jde zavést ve dvou krocích: (1) čisté moduly (`astronomy_checks`, `sun_moon_checks`, `milky_way_checks`, `planet_checks`, `deep_sky_integration_checks`, `constellation_checks`, `visibility_checks`) se dnes volají z `view` před fixturou světa (`tests/view_test.gd:124-132`) a mechanicky se přesunou do tenké sady `astronomy_test.gd`; (2) stromové části (`_sky_explorer_checks`, `_telescope_checks`) až s dělením `view`. Přesouvá se, nekopíruje; přijímací kritérium je shoda 16 595 kontrol Full před a po a nula selhání v UI, Astronomy i Full. Podobně se `view` dělí podle naměřených časů skupin (instrumentace `--timing` před řezem) do oblastí: základní 3D a synchronizace, UI/vstup/kamery, astronomie a dalekohled, modely/animace/LOD, cache invarianty. `play_traffic` (65,3 s) je druhý kandidát na dělení — sama určuje zeď profilu Play.

Chybějící provenance v `results.json` (`tests/run.ps1:242-244`) dokládá tabulka v A4 bodě 2; návrh plnění (Commit, Dirty, StartedAt, GodotVersion, timeouty a offsety sad) patří do VIII-D. Dokumentace timeoutů se rozchází s runnerem: `docs/dev/testing.md:38` uvádí `view` 60 s, ale `tests/run.ps1:43` má 300 s (naměřených 82–87 s by dokumentovaný limit porušilo); dokumentace dále nezmiňuje `building` 90 s a `world_input` 60 s. V VIII-D sjednotit a rezervy přeměřit, ne přepočítat. V klidném měření se historické nestability (selhání `building` při zatížení, časovací guard Slunce/Měsíce) neukázaly; pravidlo, že timeout při více workerech není důkaz regrese a rozhoduje sekvenční `-Jobs 1`, zůstává.

## A4 – Tooling & DX (statická část)

**1. `-ReuseInstalled` neověřuje APK.** `tools/experiment-3d-android.ps1:147` vyžaduje přesné předinstalované APK, ale `tools/experiment-3d-android.ps1:316` instalaci přeskočí bez kontroly (hashe na `:311`, `:341` kryjí fixturu a svět). `tools/performance_android.ps1` instaluje vždy (`:33`), problém nemá. Návrh (VIII-E): `pm path` + `sha256sum base.apk` proti `Get-FileHash`; neshoda → znovuinstalace přes `install -r` bez odinstalace (zachová uložený svět, odpovídá Family Link ochraně a povinnému `-KeepInstalled` na `tools/experiment-3d-android.ps1:144`) a zápis do výstupu. Fallback `versionCode` jen nouzově s varováním.

**2. Provenance výsledků.** `results.json` má jen `Profile/Jobs/Seconds/Checks/FailedSuites/Suites` (`tests/run.ps1:242-243`) — bez commitu, dirty, hashe diffu, verze Godotu, času, timeoutů a offsetů sad, takže kritickou cestu ani revizi z něj nelze rekonstruovat. Benchmark JSONy commit mají pod různými klíči (`base_commit`/`source_commit`/`baseline_commit`), dirty nikde. Návrh: jednotné klíče `Commit/Dirty/StartedAt/GodotVersion` přes `tests/run.ps1` a `tools/android-common.ps1` (VIII-D pro testy, VIII-E pro benchmarky).

**3. Release draft.** Ruční kontrola v `work/release-actions.md:128-138` jde skriptem kromě zkoušky na zařízení; [PLAN.md](PLAN.md):11 to eviduje. Navrhuji `tools/verify-release-draft.ps1` (VIII-E).

**4. Souběh a příprava worktree.** Bezpečné: GUID temp složky, `.godot` cache per worktree, headless bez portů. Sdílené: jeden `adb` server a balík na zařízení, `user://` společné všem worktree (platí `persistence_enabled = false`), sdílené cache stažení v `%TEMP%`. Nový worktree: jeden import cache (24,6 s studený; celkem add→test asi 29 s, viz baseline). Pravidla souběhu patří do VIII-E. Měření a statický audit se nesmí překrývat v CPU zátěži.

**5. Metriky agentů.** Dostupné z nativních záznamů (ověřeno v Maintenance V): Claude Code JSONL (deduplikace podle `message.id`), Codex sessions, OpenCode databáze, Antigravity transcripty. Relay MCP tokeny nevystavuje; `usage_limits` jsou celá procenta za sdílené účty. Moje tokeny v této relaci jsou **nedostupné**. Sběrač z nativních záznamů patří do VIII-E (příprava), běhy do VIII-F.

## A5 – Protokol baseline efektivity agentů (příprava)

Zdroj: [work/maintenance-benchmarks.md](maintenance-benchmarks.md) (zmrazeno 2026-12-07 nad `4bca66f`) a [work/maintenance-v.md](maintenance-v.md) §3.

### T1 – Geometrická oprava v `walkway_crossings.gd` (S) — použitelné

Cíl existuje, chyba trvá: `scripts/walkway_crossings.gd:251` pořád `clampf(...)`, ačkoli funkce zná `closed` (`:249`) a pro mezery přes šev počítá (`:257`, `:274`).

> V `scripts/walkway_crossings.gd` oprav v `_zebra_ok` vzorkování `offset + side` tak, aby na uzavřeném silničním okruhu (`closed == true`) přecházelo přes šev pomocí `fposmod(offset + side, length)` místo `clampf` (stejně jako `_road_tangent`), s pojistkou pro `length < 1.0`. Do `tests/building_test.gd` přidej deterministický regresní test s uzavřeným silničním okruhem, kde lesní úsek leží těsně před švem a chodník protíná silnici těsně za švem: ověř, že zebra nevznikne, a že na stejném okruhu daleko od lesního úseku zebra vznikne. Ověř spuštěním `tests/run.ps1 -Suite building`.

Korekce z baseline: poloměr lesa je 26 jednotek, takže test potřebuje les končící asi na `length - 30` až `length - 32`. **Akceptace:** vzorkování přes šev vč. pojistky; test selhává před a prochází po opravě; `building` 0 selhání bez BOM.

### T2 – Ukládaný atribut lampy se Zpět/Znovu (M) — použitelné po opravě fixture

`manual_off` nikde není (ověřeno), `WorldStore.VERSION` je 43 (`scripts/world_store.gd:35`) a schéma lampy používá `position` pole. Zadání pro VIII (sémantika původní, fixture aktualizovaná, před běhy zmrazit; věta o umístění je součástí zadání, jak byl pilot zadán):

> Přidej k lampě (`scripts/lamp.gd`) volitelnou vlastnost `var manual_off := false`, která se ukládá a validuje v ukládání (volitelný boolean `"manual_off"`, výchozí `false`) a zachovává se při Zpět/Znovu (beze změny vizuálního chování, pokud `manual_off == false`). Umístění v ukládání a historii zvol podle `ARCHITECTURE.md`. Do `tests/world_store_test.gd` přidej deterministický test, který: (1) načte starší JSON svět (současné schéma, `VERSION` 43) s lampou bez klíče `"manual_off"`, ověří `lamp.manual_off == false` a explicitně ověří, že validace odmítne neboolovskou hodnotu klíče `"manual_off"`, (2) přepne `lamp.manual_off = true`, zapíše krok historie a ověří Zpět (`false`) a Znovu (`true`) — až před uložením, protože načtení světa historii maže, (3) uloží a znovu načte svět a ověří `lamp.manual_off == true`. Ověř spuštěním `tests/run.ps1 -Profile Saving`.

**Akceptace:** starý JSON → `false` a projde validací; validace explicitně odmítne neboolovskou hodnotu; Zpět `false`, Znovu `true` před uložením; uložení/načtení zachová `true`; `Saving` 0 selhání bez BOM.

### T5 – Hlídaná chyba vstupu `_begin_feature` (S, UI/vstup) — nový návrh

Kandidát z [PLAN.md](PLAN.md):39. Ověřeno: `scripts/main.gd:5210` čte `Toolbar.FEATURE_ACTIONS[_tool]` bez hlídání, `Action.STATION` v mapě není (`scripts/toolbar.gd:73`), přímé API (`_select_tool(Action.STATION)` + `_begin_feature(pos)`) spadne.

> V `scripts/main.gd` ve funkci `_begin_feature` přidej hlídání: pokud `existing` je `null` a aktivní nástroj není klíčem v `Toolbar.FEATURE_ACTIONS`, funkce bez umístění a bez chyby skončí (no-op). Do sady `tests/building_test.gd` přidej deterministický regresní test: vyber Stanici přes veřejné API, zavolej `_begin_feature(pos)`, ověř žádnou chybu, žádnou stavbu a nezměněný stav světa; ověř zároveň, že běžný nástroj (Lampa) stavbu umístí přes `_begin_feature` a dokončovací `_finish_feature` (samotné `_begin_feature` zakládá jen náhled). Ověř spuštěním `tests/run.ps1 -Suite building`.

**Akceptace:** přímé volání se Stanicí je no-op bez chyby; test selhává před a prochází po opravě; běžný nástroj dál umísťuje přes `_begin_feature` + `_finish_feature`; sada `building` 0 selhání. Alternativu pro Planetárium (fáze Venuše/Merkuru ve `standard` fallbacku, [PLAN.md](PLAN.md):29) zatím nezmrazuji — potřebuje průzkum bakeru `scripts/view3d/planet_layer.gd:463`. T3/T4 pro VIII nepoužívám (T3 velká, T4 opravena).

### Pilot VIII-A (n = 1)

Rámec pilotních běhů: výchozí revize `6057a3ea…`, větev `bench/viii-a-pilot-tN` (jen lokálně, neintegrovat do `main`), jedna úloha na vlákno; hotovo = commitnutý strom + čistý `git status` + doběhlé cílené ověření v témže tahu, bez push a bez Full; report obsahuje SHA, výsledek cílené sady, časy, počet volání nástrojů a opravných iterací, tokeny jako „nedostupné“ (Muse je nevystavuje). Běžely souběžně třemi vlákny Ember Max, proto jsou časy testů jen orientační (`building` 28–30 s souběžně proti sekvenčnímu měření). Jeden běh na úlohu není důkaz, jen ověření proveditelnosti protokolu.

| Úloha | Commit | Čas práce | Testy | Volání nástrojů | Opravné iterace | Akceptace / kvalita (posouzení vedoucím z diffu) |
|---|---|---|---|---|---|---|
| T1 | `69f42832` | 10:19:33–10:24:15 (4 min 42 s) | `-Suite building`: před opravou 979 kontrol / 1 selhání (nový test), po opravě 979 / 0; 3 běhy ≈ 111 s zdi (vč. importu) | ≈ 41 | 1 (parse error inference typu) | splněno; 2 soubory +26/−1; správně `fposmod` jen pro `closed and length >= 1.0` |
| T2 | `0a0b1df6` | 10:19:36–10:24:28 (4 min 52 s) | `-Profile Saving` PASS, runner 28,1 s (44,8 s vč. importu) | ≈ 49 | 0 | splněno vč. odmítnutí nevalidního typu; umístění v `scripts/entity_state.gd` (capture/apply/validate) + `scripts/lamp.gd`; drobnost: klíč `manual_off: null` přibyl do plného snímku všech staveb, nejen lamp |
| T5 | `b936a875` | 10:19:44–10:24:26 (4 min 42 s) | `-Suite building` před opravou selhává, po opravě PASS; 30,3 s + 30,1 s | ≈ 55 | 0 | splněno; 1řádkové hlídání `FEATURE_ACTIONS.has(_tool)`; test v `tests/building_test.gd` |

**Závěry pilotu.** (1) Všechny tři úlohy jsou na 6057a3e použitelné a deterministicky ověřitelné; T1 a T5 mají ověřenou polaritu selže-před/projde-po. (2) Pilot odhalil dvě nejasnosti zmražených textů, opravené výše před VIII-F: u T2 pořadí kroků (Zpět/Znovu před uložením, protože načtení světa maže historii) a explicitní kontrola odmítnutí neboolovské hodnoty; u T5 dokončovací `_finish_feature` pro běžný nástroj a zmražená sada `building`. To je hlavní přínos pilotu. (3) Rozlišovací schopnost na straně pracovníka je malá: úlohy vyřeší za asi 5 minut a 0–1 iteraci, z toho asi 1,5–2 minuty jsou testy, takže změny instrukcí (VIII-B) se u pracovníka projeví jen málo. Primární A/B metriky VIII-F proto mají být na straně vedoucího (počet požadavků, tokeny z nativních záznamů Claude Code/Codex) a review (počty nálezů a kol, iterace), u pracovníka čas, volání nástrojů a iterace. Poběží-li VIII-F, doporučuji ji doplnit jednou střední úlohou (M) mimo oblasti refaktorované ve VIII-C (aby výsledky „před/po“ nezkreslila současná změna kódu) a pouštět běhy sekvenčně, ne souběžně. (4) Náklady pilotu: 3 vlákna × asi 5 minut, Muse týdenní kvóta před VIII-A 18 % (konečný stav doplní vedoucí). Plné n = 3 × 3 úlohy × před/po je tedy na straně pracovníka levné; drahá je část vedoucího a reviewera.

### Zmražený protokol měření (VIII-F)

Revize 6057a3e pro baseline „před“, po VIII-B/D/C stejné úlohy na nové revizi; pracovník Ember Max, vedoucí stejný pro všechna kola, reviewer Sol Medium `readOnly: true` zvlášť číslovaný; čisté worktree, stav `.godot` cache zaznamenán, žádné souběžné měření, nejméně 3 běhy na úlohu a konfiguraci, hlásí se medián a rozsah bez statistických nároků. Metriky na běh: akceptace ano/ne; nálezy review P1/P2/P3 a opravná kola; tokeny (vstup bez cache, cache read/write, výstup, reasoning) zvlášť vedoucí/pracovník/reviewer; počty modelových požadavků, volání nástrojů a delegací; wall-clock práce, z toho čas testů, a organizační čekání zvlášť; delta `usage_limits` s poznámkou o sdíleném účtu. Nedostupné se zapisuje jako „nedostupné“, nikdy jako 0 ani z bajtů; navíc odchylky od pravidel (chybějící `.uid`, BOM, změna mimo rozsah).

## Systémové příčiny nálezů

- **Append-only instrukce:** každá etapa připisuje novou zkušenost do normativního dokumentu místo konsolidace (`work/ai-workflow.md` +10,7 kB od 0.31.0). Náprava ve VIII-B: zkušenosti do historie, jádro jen konsolidací a deduplikací.
- **Napojování na composition rooty privátními přístupy:** nové funkce (Planetárium) se vážou na `main.gd`/`world_view.gd`/`view_mode.gd` přes `_pole` místo malých API; testy to zrcadlí monolitickým `tests/view_test.gd`. Náprava ve VIII-C (C1) a dělením `view` ve VIII-D.
- **Chybějící provenience výsledků:** bez commitu a dirty flagu v `results.json` ověřuje vedoucí stav ručně (lekce Sky II: čas commitu proti času `results.json`). Razítko ve VIII-D přímo snižuje počet požadavků vedoucího.
- **Dokumentace s čísly řádků stárne:** mapa `scripts/main.gd` v `ARCHITECTURE.md` zastarala o 900 řádků. Náprava v C2/VIII-B: místo rozsahů řádků názvy funkcí.
- **Zastaralá lokální báze vláken (nový nález):** lokální `main` v hlavním checkoutu byl při zadání tohoto okénka o 73 commitů pozadu za `origin/main`; Relay zakládá worktree z lokálního HEAD, takže vlákna startují ze zastaralé báze, ručně přepínají a Relay pak hlásí zavádějící seznam změněných souborů včetně `scripts/`. Pravidlo do VIII-B/VIII-E: výchozí revize se v zadání uvádí jako ověřený `origin/main` (`git fetch` + ověření SHA před prací), nebo se lokální `main` průběžně udržuje aktuální.

## Cíle okénka VIII – realističnost

| Cíl | Hodnocení | Navržený cíl |
|---|---|---|
| Povinné instrukce | 31 723 B (vedoucí) / 10 065 B (pracovník); cesta k ≤22 kB rozepsána v A2 | ≤ 22 000 B vedoucí; pracovník ≲ 9 300 B |
| Tokeny −20–30 % | Měřitelné jen u vedoucího (Claude Code JSONL, Codex sessions) a reviewera; tokeny Muse nedostupné | U pracovníka měřit čas, volání nástrojů a iterace; tokenový cíl jen pro vedoucího/reviewera |
| Požadavky vedoucího | Dnes platí ruční ověřování bez provenance (Sky II) | −25 až −40 % (razítka ve VIII-D + kratší jádro ve VIII-B) |
| Cílené testy | Dnes každá změna pohledu platí celé `view` 82–87 s | −30 až −50 % (dělení `view` + profil Astronomy, viz A3) |
| Full | 130,8 s při 3 workerech; 116,8 s (−10,7 %) při 4; model LPT @4 −24 % | −15 až −25 % jen kombinací 4 workerů + LPT; strop 4 workerů je limit `tests/run.ps1:8` |
| Preload cykly | 0 už dnes | Udržet 0 (ne „dosáhnout“) |
| Privátní přesahy | Produkční `world._a._b` = 2, přímé zápisy `SkyExplorer` do `_vm.*` existují | Produkční `world._a._b` = 0 a 0 zápisů `SkyExplorer` do `_vm.*` |

## Prioritizace a plán VIII-B → VIII-D → VIII-E → VIII-C → VIII-F

Pořadí zachovávám: B snižuje kontext všem dalším etapám, D zlevňuje testy a důvěřuje výsledkům, E uklidí nástroje, C je nejrizikovější produkce, F nakonec měří celek.

1. **VIII-B – AI Context & Workflow (priorita 1):** cesta k ≤22 kB podle tabulky v A2 (jádro + `work/ai-workflow-history.md`), odstranění obou Sol-default vět a DeepSeek po konci OpenCode Go, a **C2**: oprava mapy a čísel v `ARCHITECTURE.md` — bez rizika, čistá dokumentace, proto už tady; rozsahy řádků nahradit názvy funkcí (řádky stárnou každou změnou, což je příčina zastarání). Dále pravidlo „výchozí revize = ověřený `origin/main` explicitně v zadání“ (příčina zastaralé lokální báze, viz Systémové příčiny). Ověření: bajtový součet obou metrik, klíčové věty v jádru, review Sol Medium, kontrolních 5 otázek na čerstvém agentovi. Sestava: pracovník Ember, reviewer Sol Medium.
2. **VIII-D – Testing Productivity (priorita 2):** razítko `Commit/Dirty/StartedAt/GodotVersion` + timeouty a offsety sad do `results.json` (`tests/run.ps1`); instrumentace časů skupin `view` (`--timing`); sada a profil **Astronomy** přesunem čistých modulů (akceptace: shoda 16 595 kontrol); dělení `view` podle naměřených časů do pěti oblastí (akceptace: shoda kontrol, profily UI/Full); LPT řazení fronty a rozhodnutí o `-Jobs 4` pro samostatné běhy (běžná souběžná práce zůstává 3); sjednocení timeoutů `docs/dev/testing.md` vs. `tests/run.ps1`; `play_traffic` jako druhý kandidát na dělení. Ověření: opakovaný Full se stejnou kontrolou 16 595 a měřitelný posun kritické cesty. Sestava: Ember + Sol Medium.
3. **VIII-E – Tooling & Automation (priorita 3):** SHA-256 identita APK u `-ReuseInstalled` (A4.1); jednotné klíče revize+dirty v benchmark JSON přes `tools/android-common.ps1`; `verify-release-draft.ps1`; pravidla souběhu agentů a přípravy worktree (A4.4) včetně pravidla ověřeného `origin/main`; sběrač metrik agentů z nativních záznamů (A4.5, příprava pro VIII-F). Ověření: D1 odmítne/reinstaluje při cizím APK, klíče v JSON, draft skript na skutečném draftu. Sestava: Ember + Sol Medium.
4. **VIII-C – Architecture (priorita 4):** C3 samoload `eye_positions`, C1 snapshot/restore API kamery (cíl: 0 zápisů `SkyExplorer` do `_vm.*` a produkční `world._a._b` = 0), C4 neblokující ilustrace jen po měření. Ověření: sada `view` + `astronomy_checks`, nový test obnovy (nadhlad i kabina; mód/subjekt/FOV/nástroj), ruční kontrola na tabletu vč. Zpět po úrovních. Závisí na B a D. Sestava: vedoucí navrhuje API, Ember implementuje po podúlohách, Sol Medium reviewuje.
5. **VIII-F – Verification & Agent Benchmark (priorita 5):** zmrazit T1/T2/T5 (včetně korekcí z pilotu) a protokol metrik; sběrač tokenů; nejméně 3 běhy na úlohu „před“ (6057a3e) a „po“ (po B/D/C), přísně sekvenčně; doplnit jednu střední úlohu (M) mimo oblasti refaktorované ve VIII-C, aby „před/po“ nezkreslila změna kódu (doporučení z pilotu). Primární A/B metriky na straně vedoucího a review, u pracovníka čas/volání nástrojů/iterace. Riziko malého vzorku se hlásí mediánem a rozsahem. Sestava: vedoucí koordinuje, Ember běží, Sol Medium hodnotí.

## Nezávislé review

(Prázdné — doplní se po review Sol Medium.)

## Otevřené otázky a neověřené oblasti

- **Git tagy:** repo nemá žádné (release commity jsou jen v dokumentech a `CHANGELOG.md`). Založení tagů by ulehčilo určení verzí přesněji než hledání v logu, ale tag vyžaduje výslovný souhlas uživatele — eviduji jako otázku pro uživatele, ne jako úkol okénka.
- Kompenzuje `_explorer_ended` (`scripts/view3d/view_mode.gd:723`) plně přímou obnovu v `SkyExplorer.exit`? Staticky nedočteno do konce; ověřit jako první krok C1.
- Proč `ARCHITECTURE.md:18` tvrdí 1 054 `world._*`, když audit měří 1 136? Sjednotit definici v C2 (VIII-B).
- Tokeny pracovníka Muse jsou v této relaci nedostupné; kde Muse ukládá per-thread záznamy, jsem neověřoval. Sběrač VIII-E/F to musí zjistit, jinak zůstane „nedostupné“.
- Fáze Venuše/Merkuru ve `standard` fallbacku ([PLAN.md](PLAN.md):29) potřebuje před zadáním průzkum bakeru `scripts/view3d/planet_layer.gd:463`.
- Skutečný běh Full s LPT řazením a 5 workerů (dnes strop validace), časy skupin uvnitř `view` a čas čistého astronomického bloku samostatně — vše k ověření ve VIII-D, ne v tomto auditu.
