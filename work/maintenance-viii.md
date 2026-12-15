# Maintenance VIII-A – statický audit a baseline

- **Výchozí revize:** `6057a3ea47e11f5bdda260c822911f5cfcfff55c` (ověřeno `git rev-parse HEAD`)
- **Větev:** `maintenance/viii-a-audit-baseline`; měření testů sloučeno z větve `maintenance/viii-a-test-baseline` (`2f56e38`, merge `be33c667`)
- **Datum:** 2026-12-15
- **Strojová data:** [statický audit](benchmarks/maintenance-viii-a-static-2026-12-15.json) · [měření testů](benchmarks/maintenance-viii-a-testing-2026-12-15.json)

## Shrnutí pro uživatele

Architektura se od Maintenance V v základech nezhoršila: preload cykly dál nejsou žádné a produkční privátní řetězy jsou jen 3. Nový dluh je v Planetáriu, kde `SkyExplorer` sahá do privátních polí `ViewMode` (dvě pravděpodobné vstupní chyby po návratu z pozorování řeší nová malá oprava C0 hned po VIII-B). Povinné AI instrukce narostly z 20 105 B na **31 723 B pro vedoucího** a **10 065 B pro pracovníka** hlavně append-only připisováním zkušeností. Výchozí vedoucí je Neon Medium (rozhodnuto uživatelem v zadání VIII-A); obě „Sol je výchozí“ věty jsou zastaralý pozůstatek benchmarku. Plné testy trvají 130,8 s při 3 workerech a 116,8 s při 4; zeď určuje sada `view` (87 s), protože startuje až v 43,5 s. Nový worktree je připravený asi za 29 s. `results.json` nemá commit ani dirty flag a `-ReuseInstalled` neověřuje identitu APK. Úlohy T1, T2 i T5 jsou pilotem ověřené jako použitelné.

## Metodika

- **Verze:** repozitář nemá git tagy (ověřeno lokálně i `ls-remote`). Místo nich release commity: 0.30.0 = `4bca66f8`, 0.31.0 = `57a4ff53`, 0.36.0 = `64907429`, 0.41.0 = `6057a3ea`.
- **Povinné instrukce vedoucího:** `AGENTS.md` + `CLAUDE.md` + `work/ai-workflow.md` v bajtech na disku (původní definice [work/maintenance-ii.md](maintenance-ii.md) §2, [work/maintenance-v.md](maintenance-v.md):18-21; rekonstrukce přesně vrací historických 20 105 B). **Povinné pro pracovníka:** `AGENTS.md` + „pravidla předání“ z `work/ai-workflow.md`, která pracovníkovi ukládá `AGENTS.md:5` — §2 body 7–8 (jedna větev; obsah předání), §3.7 (zadání, podklady, izolace) a jádro §3.8 bez zkušeností (převzetí a review). Bajty nejsou tokeny; spotřebu určuje prompt cache klienta.
- **Statický audit (A1/A2/A4/A5):** jen čtení, `git log` a skripty z `%TEMP%\vlacky-viii-audit*.py`; graf z `preload`/`load`, priváty regexem bez komentářů a řetězců.
- **Měření testů (A3):** větev `maintenance/viii-a-test-baseline` na 6057a3e, sekvenčně, časy z `results.json` (viz A3).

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

- **Preload graf:** 243 souborů, 863 unikátních hran přes `preload`, 867 včetně literálních `load`, **0 cyklů**; jediný samoodkaz přes `load` v `scripts/view3d/animal_model.gd:119`. Fan-out `scripts/main.gd` 80.
- **`world._*`:** 1 136 v `scripts/` (48 souborů), 2 180 v `tests/`. Obecné `._*` v `scripts/`: 1 593 výskytů, 235 volání.
- **Řetězy `world._a._b`:** 70 celkem, v produkci 3 (`scripts/view3d/sky_explorer.gd:368`, `:454`, `scripts/playground.gd:173`).
- **`static var` ve `scripts/view3d/`:** 11 cache proměnných, žádný globální přepínač (drží je instanční `RenderOptions`).

### Časy testů a importu (z měřicí větve)

Měřeno sekvenčně na 6057a3e (Windows PC, PowerShell 5.1, Godot 4.7.2.stable, zahřátá cache). Všech 8 běhů prošlo; Full dává 16 595 kontrol jako finální ověření 0.41.0 — shodný součet; rozdíl revizí `33fc1e11` → `6057a3e` je jen dokumentační (viz A3).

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
| Přesahy `world._a._b` v produkci | 6 | 3 | Lepší |
| `world._*` v `scripts/` | 1 054 / 47 (`ARCHITECTURE.md:18`) | 1 136 / 48 | Mírný nárůst; číslo v dokumentu zastaralé |
| Globální přepínače 3D | 0 | 0 přepínačů, 11 `static var` cache | Drží pro přepínače |
| `scripts/entity_state.gd` | nový modul | 248 L, pole dne přes něj | Drží, používán |
| ViewMode ↔ Explorer | neexistovalo | obousměrné privátní přístupy, ruční snapshot | Nový dluh (Etapa IV) |

**Odpovědnosti.** `scripts/main.gd` (7 680 L, 340 funkcí) je composition root a zároveň vstup, ukládání, historie, sezóny a fasáda `request_*` (od `scripts/main.gd:7407`); mapa v `ARCHITECTURE.md:52-67` je zastaralá o asi 900 řádků (tvrdí 6 754; `_ready` skutečně 525, `_draw` 7310). `scripts/view3d/world_view.gd` (4 130 L) nese materiály, přestavbu, sync, oblohu a pózy kabiny. `scripts/view3d/view_mode.gd` (1 589 L) vlastní přechody režimů, kameru a HUD. `scripts/road_traffic.gd` je od 0.31.0 skoro stejný; `scripts/astronomy/` je čistý statický model bez `Node`.

**Přechody a kamera.** Přechod MAP/3D vlastní `ViewMode.set_mode` (`scripts/view3d/view_mode.gd:365-428`, příprava `_prepare` `:436-463`, návrat kamery `:416-419`). Pozorování není jeho režim: `SkyExplorer.enter` (`scripts/view3d/sky_explorer.gd:336-404`) ručně uloží 16 polí a `exit` je píše přímo do `_vm.*` (`:440-457`), vč. `_vm.mode` bez `changed.emit` (`scripts/view3d/view_mode.gd:428`); FOV se obnovuje vždy (`scripts/view3d/sky_explorer.gd:437-438`). Nové pole kamery se musí přidat i do snapshotu, jinak se tiše ztratí. Dalekohled přidává třetí úroveň (`scripts/view3d/sky_telescope.gd:326`, `:356`).

**Asynchronní načítání.** Vzory jsou opatrné: nejvýš jeden `load_threaded_request` (`scripts/view3d/constellation_layer.gd:381`), výsledek jen pro stále zobrazený záznam (`:393-403`), při skrytí doběhne přes `_drain_art_load` (`:452-458`); obdobně `scripts/sky_voice.gd:154`. Slabina: `_finish_art_load` (`scripts/view3d/constellation_layer.gd:408-416`) blokuje přes `load_threaded_get`.

**Duplicity.** (1) `_zebra_ok`: pro mezery přes šev umí (`scripts/walkway_crossings.gd:257`, `:274`), vzorkování ne (`:251` pořád `clampf`); `_road_tangent` (`:1150-1159`) používá `fposmod` — to je úloha T1. (2) Shader + `standard` fallback pro každou oblohovou vrstvu — záměrná cena za PowerVR, ale každá funkce se platí dvakrát. (3) 38 jednorázových capture sond v `tools/*.gd`. (4) HUD kabiny (`Control`) vs. kreslený overlay pozorování není duplicita ke sloučení.

**Testovatelnost.** Data vlastní `WorldState`, pohledy čtou DTO a mění hru přes `Main.request_*`. V ovládání ale `ViewMode`/`SkyExplorer`/`SkyTelescope` vzájemně obcházejí privátní pole (přes 100 výskytů `._*` mimo `world._*`). Doprava, přechody a dalekohled jdou ověřit jen integrovaně přes celý `Main`, proto je `tests/view_test.gd` nejčastěji měněný soubor.

### Návrhy refaktoringů (etapa VIII-C, kromě C2)

| # | Změna | Soubory | Riziko | Ověření |
|---|---|---|---|---|
| C1 | Snapshot/restore API kamery ve `ViewMode`; konec zápisů `SkyExplorer` do `_vm.*`; vyčištění stavu vstupu při předání ovládání a obnova viditelnosti HUD (chování opravené v C0 pak C1 zachová, včetně regresních kontrol z C0) | `scripts/view3d/view_mode.gd`, `scripts/view3d/sky_explorer.gd` | Střední | sada `view`, test obnovy módu/FOV a dotyků, ruční A/B na tabletu |
| C3 | Odstranit samoload v `scripts/view3d/animal_model.gd:119` | `scripts/view3d/animal_model.gd` | Nízké | přímá kontrola geometrie očí v `tests/character_lod_checks.gd:2038-2050` |
| C4 | Neblokující předání ilustrací jen pro herní cestu, až po naměřeném záseku; blokující kontrakt pro testy a capture (`scripts/view3d/constellation_layer.gd:424-437`) zachovat | `scripts/view3d/constellation_layer.gd:408-416` | Nízké–střední | měření na zařízení + `astronomy_checks` |

(C2 — oprava mapy a čísel v `ARCHITECTURE.md` — je přesunut do VIII-B, viz tam.) Plošné dělení velkých composition rootů nenavrhuji.

## A2 – AI Context & Workflow Audit

**Nález: výchozí vedoucí je Neon Medium (rozhodnuto uživatelem).** Zadání VIII-A znění strategie potvrzuje: Neon (vedoucí) + Ember (pracovník) + Sol Medium (reviewer). Věty „Sol Medium je výchozí vedoucí“ (`work/ai-workflow.md:70`) a „Sol Medium je výchozí i pro běžnou koordinaci“ (`work/ai-workflow.md:46`) jsou zastaralý pozůstatek benchmarku kolotoče z 12.–13. 12. 2026 — jediný běh na model, který se sám označuje za neprůkazný ([work/ai-leader-benchmark.md](ai-leader-benchmark.md):19). VIII-B obě věty odstraní a výsledek benchmarku přesune do historie. Zbytek dokumentu (`AGENTS.md:33`, §1, tabulka, §3.1 `work/ai-workflow.md:69`) s Neonem souhlasí, primární reviewer Sol Medium je konzistentní všude.

**Duplicity a historická zátěž.** Tabulka rolí (`work/ai-workflow.md:26-40`) kopíruje odrážky §1 — má zůstat tabulka (nese sdílení kvót pro §3.4) a odrážky se zruší; výchozí sestava, delegování a review jsou jinak vždy v `AGENTS.md` i v `work/ai-workflow.md`, takže `AGENTS.md` tvoří 77 % pracovníkova kontextu. Vzory jednoho zdroje už fungují u testů (`AGENTS.md:45-52` → `docs/dev/testing.md`) a Androidu (`AGENTS.md:54-58` → `docs/dev/android-perf.md`). §3.8 Sky II a IV (asi 3 472 B) čte každý vedoucí před každým úkolem; §3.3–§3.6 (asi 3 171 B) potřebuje jen volba modelu. OpenCode Go končí **17. 12. 2026** (`work/ai-workflow.md:87`); řádky DeepSeek se bez úpravy stanou mrtvými, ale stále načítanými instrukcemi.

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

Pracovník: asi 10 065 B → **asi 9 300 B** (jen zkrácení `AGENTS.md`). Rozpočet 21 500 B je **odhad**. Výřezy pracovní metriky přesně: `AGENTS.md` celý, z `work/ai-workflow.md` §2 body 7–8, §3.7 celý a jádro §3.8 (řádky 132–137). Ve VIII-B se má měřit skutečně načítaný kontext podle role a klienta (u Claude včetně `CLAUDE.md`). Žádné tvrdé pravidlo se nestěhuje: delegování sdílené simulace, souhlas uživatele, worktree izolace, `-KeepInstalled`, zákaz `user://`, dokončovací podmínka i zákaz `--headless` pro capture, ověření diffu po pádu vlákna (`work/ai-workflow.md:147-150`) a podmínky neověřeného účtování se zákazem neoficiálního zjišťování kvóty (`:85-89`, `:109`) zůstávají doslovně. Do historie jdou příběhy Sky II/IV, benchmark kolotoče a stavy předplatných; v jádru zůstávají jejich normativní věty: měřitelná kritéria, hotovo = commit + doběhlé testy, po dvou iteracích eskalace (u geometrie včas), průběžné rendery, hledání souběhů async načítání. Eskalační hranice 3 vs. 2 se sjednotí na jednu větu. Akceptace VIII-B = **mapa pravidel: pravidlo → nové závazné umístění → role, která ho načte včas** (žádné pravidlo jen v historii).

## A3 – Testing Productivity Baseline

Měřeno na 6057a3e sekvenčně, profily přes `tests/run.ps1`, časy z `results.json`; každý profil jednou, Full navíc opakovaně (rozptyl zdi −1,2 %). Opakované běhy pro srovnání: `.\tests\run.ps1 -Profile Full -Jobs 3` a `.\tests\run.ps1 -Profile Full -Jobs 4`, vždy na čistém stromu se zahřátou cache. Citovaný finální Full vydání 0.41.0 (16 595 kontrol) přitom běžel na revizi `33fc1e11` ([work/astronomical-sky.md](astronomical-sky.md):664-665); rozdíl revizí `33fc1e11` → `6057a3e` je jen dokumentační; shodný součet 16 595 sám o sobě není důkaz stejného pokrytí (proto manifest v kritériu níže) ani srovnatelnosti časů. Součet časů sad Full je 373,7 s; ideální dolní hranice při 3 workerech 124,6 s, naměřeno 130,8 s (využití 95,2 %). `view` startuje až po `play_roads` v 43,5 s a její konec určuje zeď; samotné přesunutí `view` na první místo zeď nezlepší (model 133,2 s), pomáhá až plné sestupné řazení podle naměřených délek (LPT). Model fronty: fronta v pořadí profilu, uvolněný worker bere další sadu; u dělení `view` se započítává režie +4–6 s na díl. LPT při 4 workerech z časů běhu `-Jobs 4` dává 99,09 s, tj. −15,2 % vůči 116,82 s při současném pořadí @4 a −24,2 % vůči 130,80 s @3; pro cíl používáme tuto hodnotu. Hodnota 95,43 s v testovacím JSON je simulace z časů běhu `-Jobs 3` (jiné vstupy inflace sad), proto se liší a pro cíl @4 se nepoužívá. Interakce: při 3 workerech zeď stojí na celkové práci (LPT −4,6 %, rozsekání `view` nepomůže); při 4 workerech je naměřeno 116,8 s (−10,7 %) a LPT model dává 99,1 s (−24,2 %); při 5 workerech by zeď byla přesně čas `view`, ale runner nad 4 workery odmítne (`tests/run.ps1:8`). Doporučení: 3 workery ponechat pro běžnou souběžnou práci, 4 workery pro samostatné plné běhy na volném stroji; rezerva timeoutů při 4 workerech zůstává nad dvojnásobkem na nejhorší sadě (`world_store` 47 % limitu). Komentář v `tests/run.ps1:19-20` („nejdelší sady startují první“) pro `view` neplatí — je v pořadí pátá.

Sada `view` (`tests/view_test.gd`, 6 806 řádků, 82–87 s, 10 602 kontrol) je monolit nad jedním světem (`_run()` v `tests/view_test.gd:31-428`) bez časů skupin, takže rozpad na oblasti dnes nejde změřit; každá nová sada zaplatí asi 4–6 s režie (`--garden-only`: 31 kontrol za 6,1 s). Profil **Astronomy** jde zavést ve dvou krocích: (1) čisté moduly (`astronomy_checks`, `sun_moon_checks`, `milky_way_checks`, `planet_checks`, `deep_sky_integration_checks`, `constellation_checks`, `visibility_checks`) se dnes volají z `view` až po vytvoření světa (`TestSupport.fresh_world`, `tests/view_test.gd:115`; volání `tests/view_test.gd:124-132`) a přesunou se do tenké sady `astronomy_test.gd`, přičemž obě volání `run_in_tree` (`tests/view_test.gd:129`, `:131`) se musí zachovat (potřebují `SceneTree`, ne obsah světa); (2) stromové části (`_sky_explorer_checks`, `_telescope_checks`) až s dělením `view`. Přesouvá se, nekopíruje. Shoda počtu 16 595 kontrol jako kritérium **nestačí**: runner čte jen závěrečný souhrn (`tests/run.ps1:214`), takže vynechanou kontrolu může zakrýt duplicita jiné. Akceptační kritérium dělení proto je: před dělením zachytit manifest stabilních identifikátorů kontrol (název/zpráva + parametry + četnost) z Full a porovnat seznamy před/po, včetně příslušnosti kontrol k profilům UI a Astronomy, a ověřit výchozí stav sdílených fixtur; manifest je první krok VIII-D. Podmínkou je navíc výslovné PASS (0 selhání) pro profily Full, UI i Astronomy vedle shody manifestu. `view` se pak dělí podle naměřených časů (instrumentace `--timing` před řezem) do oblastí: základní 3D/synchronizace, UI/vstup/kamery, astronomie/dalekohled, modely/LOD, cache invarianty. `play_traffic` je druhý kandidát na dělení.

Chybějící provenance v `results.json` (`tests/run.ps1:242-244`) dokládá tabulka v A4 bodě 2; návrh plnění (Commit, Dirty, StartedAt, GodotVersion, timeouty a offsety sad) patří do VIII-D. Dokumentace timeoutů se rozchází s runnerem: `docs/dev/testing.md:38` uvádí `view` 60 s, ale `tests/run.ps1:43` má 300 s (naměřených 82–87 s by dokumentovaný limit porušilo); dokumentace dále nezmiňuje `building` 90 s a `world_input` 60 s. V VIII-D sjednotit a rezervy přeměřit, ne přepočítat. V klidném měření se historické nestability (selhání `building` při zatížení, časovací guard Slunce/Měsíce) neukázaly; pravidlo, že timeout při více workerech není důkaz regrese a rozhoduje sekvenční `-Jobs 1`, zůstává. Cíle −30 až −50 % pro cílené testy a −15 až −25 % pro Full se ověří až na změřených časech skupin `view` a na skutečném běhu s LPT řazením, ne na modelu.

## A4 – Tooling & DX (statická část)

**1. `-ReuseInstalled` neověřuje APK.** `tools/experiment-3d-android.ps1:147` vyžaduje přesné APK, ale `:316` instalaci přeskočí bez kontroly (hashe na `:311`, `:341` kryjí fixturu a svět). `tools/performance_android.ps1` instaluje vždy (`:33`). Návrh (VIII-E): `pm path` + `sha256sum base.apk` proti `Get-FileHash`; neshoda → `install -r` bez odinstalace (zachová uložený svět; Family Link a povinný `-KeepInstalled` na `tools/experiment-3d-android.ps1:144`) se zápisem do výstupu; `versionCode` jen nouzový fallback s varováním.

**2. Provenance výsledků.** `results.json` má jen `Profile/Jobs/Seconds/Checks/FailedSuites/Suites` (`tests/run.ps1:242-243`) — bez commitu, dirty, hashe diffu, verze Godotu, času, timeoutů a offsetů sad, takže kritickou cestu ani revizi z něj nelze rekonstruovat. Benchmark JSONy commit mají pod různými klíči (`base_commit`/`source_commit`/`baseline_commit`), dirty nikde. Návrh: jednotné klíče `Commit/Dirty/StartedAt/GodotVersion` přes `tests/run.ps1` a `tools/android-common.ps1` (VIII-D pro testy, VIII-E pro benchmarky).

**3. Release draft.** Ruční kontrola v `work/release-actions.md:128-138` jde skriptem kromě zkoušky na zařízení; [PLAN.md](../PLAN.md):11 to eviduje. Navrhuji `tools/verify-release-draft.ps1` (VIII-E).

**4. Souběh a příprava worktree.** Bezpečné: GUID temp složky, `.godot` cache per worktree, headless bez portů. Sdílené: jeden `adb` server a balík, `user://` všem worktree (platí `persistence_enabled = false`), cache stažení v `%TEMP%`. Nový worktree: jeden import (add→test asi 29 s). Pravidla souběhu patří do VIII-E; měření se nesmí překrývat v CPU zátěži s jinou prací.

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

Kandidát z [PLAN.md](../PLAN.md):39. Ověřeno: `scripts/main.gd:5210` čte `Toolbar.FEATURE_ACTIONS[_tool]` bez hlídání, `Action.STATION` v mapě není (`scripts/toolbar.gd:73`), přímé API (`_select_tool(Action.STATION)` + `_begin_feature(pos)`) spadne.

> V `scripts/main.gd` ve funkci `_begin_feature` přidej hlídání: pokud `existing` je `null` a aktivní nástroj není klíčem v `Toolbar.FEATURE_ACTIONS`, funkce bez umístění a bez chyby skončí (no-op). Do sady `tests/building_test.gd` přidej deterministický regresní test: interním voláním `_select_tool(Action.STATION)` a `_begin_feature(pos)` (jako v pilotu; nejde o veřejné API) ověř žádnou chybu, žádnou stavbu a nezměněný stav světa; ověř zároveň, že běžný nástroj (Lampa) stavbu umístí přes `_begin_feature` a dokončovací `_finish_feature` (samotné `_begin_feature` zakládá jen náhled). Ověř spuštěním `tests/run.ps1 -Suite building`.

**Akceptace:** přímé volání se Stanicí je no-op bez chyby; test selhává před a prochází po opravě; běžný nástroj dál umísťuje přes `_begin_feature` + `_finish_feature`; sada `building` 0 selhání. Alternativu pro Planetárium (fáze Venuše/Merkuru ve `standard` fallbacku, [PLAN.md](../PLAN.md):29) zatím nezmrazuji — potřebuje průzkum bakeru `scripts/view3d/planet_layer.gd:463`. T3/T4 pro VIII nepoužívám (T3 velká, T4 opravena).

### Pilot VIII-A (n = 1)

Rámec pilotů: revize `6057a3ea…`, větve `bench/viii-a-pilot-tN` (jen lokálně); hotovo = commit + čistý strom + doběhlé cílené ověření v témže tahu, bez push a bez Full; report: SHA, sada, časy, volání nástrojů, iterace, tokeny „nedostupné“. Běhy souběžně třemi vlákny Ember Max, časy testů jen orientační (`building` 28–30 s souběžně). Jeden běh na úlohu není důkaz, jen ověření proveditelnosti.

| Úloha | Commit | Čas práce | Testy | Volání nástrojů | Opravné iterace | Akceptace / kvalita (posouzení vedoucím z diffu) |
|---|---|---|---|---|---|---|
| T1 | `69f42832` | 10:19:33–10:24:15 (4 min 42 s) | `-Suite building`: před opravou 979 kontrol / 1 selhání (nový test), po opravě 979 / 0; 3 běhy ≈ 111 s zdi (vč. importu) | ≈ 41 | 1 (parse error inference typu) | splněno; 2 soubory +26/−1; správně `fposmod` jen pro `closed and length >= 1.0` |
| T2 | `0a0b1df6` | 10:19:36–10:24:28 (4 min 52 s) | `-Profile Saving` PASS, runner 28,1 s (44,8 s vč. importu) | ≈ 49 | 0 | splněno vč. odmítnutí nevalidního typu; umístění v `scripts/entity_state.gd` (capture/apply/validate) + `scripts/lamp.gd`; drobnost: klíč `manual_off: null` přibyl do plného snímku všech staveb, nejen lamp |
| T5 | `b936a875` | 10:19:44–10:24:26 (4 min 42 s) | `-Suite building` před opravou selhává, po opravě PASS; 30,3 s + 30,1 s | ≈ 55 | 0 | splněno; 1řádkové hlídání `FEATURE_ACTIONS.has(_tool)`; test v `tests/building_test.gd` |

**Závěry pilotu.** (1) Všechny úlohy jsou na 6057a3e použitelné a deterministicky ověřitelné; T1 a T5 mají polaritu selže-před/projde-po. (2) Pilot odhalil dvě nejasnosti zmražených textů (opraveny výše): u T2 pořadí Zpět/Znovu před uložením a explicitní kontrola odmítnutí neboolovské hodnoty; u T5 `_finish_feature` a zmražená sada `building`. To je hlavní přínos pilotu. (3) Rozlišovací schopnost u pracovníka je malá (asi 5 min a 0–1 iterace, z toho 1,5–2 min testy), takže změny instrukcí se u něj projeví málo; primární A/B metriky VIII-F mají být u vedoucího (požadavky, tokeny z nativních záznamů) a review (nálezy, kola), u pracovníka čas/volání nástrojů/iterace. Do VIII-F doporučuji jednu střední úlohu (M) mimo refaktorované oblasti VIII-C a běhy přísně sekvenčně. (4) Náklady: 3 vlákna × asi 5 min; plné n = 3 × 3 × před/po je na straně pracovníka levné, drahá je část vedoucího a reviewera (viz Spotřeba).

### Zmražený protokol měření (VIII-F)

Revize 6057a3e pro baseline „před“, po VIII-B/D/C stejné úlohy na nové revizi; pracovník Ember Max, vedoucí stejný pro všechna kola, reviewer Sol Medium `readOnly: true`; čisté worktree, stav `.godot` cache zaznamenán, žádné souběžné měření, nejméně 3 běhy na úlohu, hlásí se medián a rozsah. Pro každou roli se předem zafixuje klient, model, effort, nové vlákno, stav cache, start/konec a způsob počítání požadavků. Vedoucí Neon běží přes Antigravity (ne Claude Code/Codex), takže se dostupnost jeho tokenů a počtů požadavků z Antigravity transkriptů pro konkrétní běh ověří před VIII-F; tokeny se porovnávají jen v rámci stejného klienta a role. Metriky na běh: akceptace; nálezy review a opravná kola; tokeny (vstup bez cache, cache read/write, výstup, reasoning) zvlášť vedoucí/pracovník/reviewer; počty požadavků, volání nástrojů a delegací; wall-clock práce, čas testů a organizační čekání zvlášť; delta `usage_limits`. Nedostupné = „nedostupné“, nikdy 0; navíc odchylky od pravidel (`.uid`, BOM, rozsah). Pilot dokládá proveditelnost; úspory tokenů a požadavků jsou hypotézy. Střední úlohu a finální znění zadání zmrazit před oběma rameny.

## Systémové příčiny nálezů

- **Append-only instrukce:** každá etapa připisuje novou zkušenost do normativního dokumentu místo konsolidace (`work/ai-workflow.md` +10,7 kB od 0.31.0). Náprava ve VIII-B: zkušenosti do historie, jádro jen konsolidací a deduplikací.
- **Napojování na composition rooty privátními přístupy:** nové funkce se vážou na `main.gd`/`world_view.gd`/`view_mode.gd` přes `_pole` místo API; testy to zrcadlí monolitickým `tests/view_test.gd`. Náprava: C1 a dělení `view` (VIII-D).
- **Chybějící provenience výsledků:** bez commitu a dirty flagu v `results.json` ověřuje vedoucí stav ručně (lekce Sky II: čas commitu proti času `results.json`). Razítko ve VIII-D přímo snižuje počet požadavků vedoucího.
- **Dokumentace s čísly řádků stárne:** mapa `scripts/main.gd` v `ARCHITECTURE.md` zastarala o 900 řádků. Náprava v C2/VIII-B: místo rozsahů řádků názvy funkcí.
- **Zastaralá lokální báze vláken (nový nález):** lokální `main` byl o 73 commitů pozadu za `origin/main`; Relay zakládá worktree z lokálního HEAD, takže vlákna startují ze zastaralé báze a Relay hlásí zavádějící seznam změn. Pravidlo (VIII-B/VIII-E): výchozí revize = ověřený `origin/main` explicitně v zadání, nebo se lokální `main` udržuje aktuální.

## Cíle okénka VIII – realističnost

| Cíl | Hodnocení | Navržený cíl |
|---|---|---|
| Povinné instrukce | 31 723 B (vedoucí) / 10 065 B (pracovník); cesta k ≤22 kB rozepsána v A2 | ≤ 22 000 B vedoucí; pracovník ≲ 9 300 B |
| Tokeny −20–30 % | Měřitelné jen u vedoucího/reviewera a u Neonu až po ověření Antigravity transkriptů (viz A5); Muse nedostupné | U pracovníka čas/nástroje/iterace; tokenový cíl jen pro vedoucího/reviewera |
| Požadavky vedoucího | Dnes platí ruční ověřování bez provenance (Sky II) | −25 až −40 % (razítka ve VIII-D + kratší jádro ve VIII-B) |
| Cílené testy | Dnes každá změna pohledu platí celé `view` 82–87 s | −30 až −50 % (dělení `view` + profil Astronomy, viz A3) |
| Full | 130,8 s @3; 116,8 s (−10,7 %) @4; LPT model @4 −24 % vůči @3 | −15 až −25 % jen 4 workery + LPT (strop `tests/run.ps1:8`) |
| Preload cykly | 0 už dnes | Udržet 0 (ne „dosáhnout“) |
| Privátní přesahy | Produkční `world._a._b` = 3 (vč. `scripts/playground.gd:173`), přímé zápisy `SkyExplorer` do `_vm.*` existují | Produkční `world._a._b` = 0 (vč. playground) a 0 zápisů `SkyExplorer` do `_vm.*` |

## Prioritizace a plán VIII-B → VIII-D → VIII-E → VIII-C → VIII-F

Pořadí zachovávám: B snižuje kontext všem dalším etapám, D zlevňuje testy a důvěřuje výsledkům, E uklidí nástroje, C je nejrizikovější produkce, F nakonec měří celek.

1. **VIII-B – AI Context & Workflow (priorita 1):** cesta k ≤22 kB podle A2 (jádro + `work/ai-workflow-history.md`), odstranění Sol-default vět a DeepSeek po konci OpenCode Go, **C2** (mapa a čísla v `ARCHITECTURE.md` — jen dokumentace, proto už tady; rozsahy řádků nahradit názvy funkcí) a pravidlo „výchozí revize = ověřený `origin/main` explicitně v zadání“. Ověření: mapa pravidel, obě metriky jako odhadový rozpočet, měření načítaného kontextu podle role/klienta, review Sol Medium, kontrolních 5 otázek. Sestava: Ember + Sol Medium.
2. **C0 – Dvě vstupní chyby po návratu z Planetária (hned po VIII-B, samostatná malá oprava):** (1) tlačítko „Vrátit pohled dopředu“ zůstane v kabině skryté (`scripts/view3d/view_mode.gd:401`, `:714-715`, `:1535-1545`); (2) uvolnění prstu uvnitř Planetária nechá `_touches` ve `ViewMode` obsazené a může blokovat nový dotyk (`scripts/view3d/sky_explorer.gd:545-566`, `:604-613`, `scripts/view3d/view_mode.gd:1092-1094`, `:1217-1240`). Status: staticky doloženo review, nereprodukováno **(uzavřeno v C0: obě potvrzeny a opraveny, viz „VIII-C0 – Planetarium bugfix (výsledky)“)**. Nejdřív reprodukce (test/zařízení), pak oprava + regresní kontroly obou cest; samostatná větev s review, ne součást C1.
3. **VIII-D – Testing Productivity (priorita 3):** (0) manifest identifikátorů kontrol před dělením; razítko `Commit/Dirty/StartedAt/GodotVersion` + timeouty a offsety sad do `results.json`; instrumentace časů skupin `view` (`--timing`); sada a profil **Astronomy** přesunem čistých modulů; dělení `view` podle naměřených časů do pěti oblastí (akceptace: manifest před/po vč. profilů UI/Astronomy a stavu fixtur, ne jen počet 16 595, plus PASS s 0 selháními pro Full, UI i Astronomy); LPT řazení a rozhodnutí o `-Jobs 4` pro samostatné běhy (souběžná práce zůstává 3); sjednocení timeoutů `docs/dev/testing.md` vs. `tests/run.ps1`; `play_traffic` jako druhý kandidát na dělení. Ověření: skutečný běh LPT a posun kritické cesty. Sestava: Ember + Sol Medium.
4. **VIII-E – Tooling & Automation (priorita 4):** SHA-256 identita APK u `-ReuseInstalled`; jednotné klíče revize+dirty v benchmark JSON přes `tools/android-common.ps1`; `verify-release-draft.ps1`; pravidla souběhu a přípravy worktree vč. ověřeného `origin/main`; sběrač metrik agentů z nativních záznamů. Dále z VIII-B (bez implementace tam): zachovat reprodukovatelné skripty statického auditu v repu (dnes jen `%TEMP%\vlacky-viii-audit*.py`); obnovit skript modelování fronty testovacích sad (LPT); metodicky důležité měřicí nástroje a anonymizované podklady uchovávat mimo dočasné adresáře. Ověření: odmítnutí/reinstalace při cizím APK, klíče v JSON, draft skript na skutečném draftu. Sestava: Ember + Sol Medium.
5. **VIII-C – Architecture (priorita 5):** C3 samoload, C1 snapshot/restore API kamery (cíl: 0 zápisů do `_vm.*`, produkční `world._a._b` = 0; vč. vyčištění vstupu a obnovy HUD — C0 chyby nejdřív opraví a C1 pak toto ověřené chování zachová (regresní kontroly z C0); samotný `changed` signál chyby neopraví, odběratel nebyl nalezen), C4 jen po měření. Ověření: `view` + `astronomy_checks`, test obnovy, ruční kontrola na tabletu. Závisí na B a D. Sestava: vedoucí navrhuje API, Ember implementuje, Sol Medium reviewuje.
6. **VIII-F – Verification & Agent Benchmark (priorita 6):** zmrazit T1/T2/T5 vč. korekcí z pilotu a protokol; sběrač tokenů; nejméně 3 běhy „před“ a „po“, sekvenčně; střední úloha (M) mimo oblasti VIII-C. Primární metriky u vedoucího a review. Hlásí se medián a rozsah. Sestava: vedoucí koordinuje, Ember běží, Sol Medium hodnotí.

## Nezávislé review

Reviewer: GPT-6.2 Sol Medium (Codex, `readOnly: true`), nad `cc6e3794`. Verdikt: použitelné pro VIII-B–F po zapracování nálezů; pořadí B → D → E → C → F potvrzeno; P1 opravy projdou cíleným re-review. Ověřil: 31 723 B, růsty souborů, 1 136 / 2 180 `world._*`, schéma `results.json`, `-Jobs` 1–4, timeouty, `-ReuseInstalled` (identitu potvrzuje hash, `versionCode` jen diagnostika), piloty, žádné osobní údaje. Neověřil: Godot, testy ani zařízení (statické review).

| Nález | Obsah | Rozhodnutí vedoucího |
|---|---|---|
| P1-a (VIII-D) | 16 595 kontrol nestačí (`tests/run.ps1:214`); kritérium = manifest identifikátorů před/po vč. profilů a stavu fixtur; blok po `fresh_world` (`tests/view_test.gd:115`, `:124-132`), obě `run_in_tree` zachovat | přijato, zapracováno; manifest = první krok VIII-D |
| P1-b (VIII-B) | Výčet pravidel nepokrývá zákaz `--headless` capture, ověření po pádu vlákna, neověřené účtování a zákaz neoficiálního zjišťování kvóty; akceptace = mapa pravidel; 21,5 kB je odhad; měřit načítaný kontext podle role/klienta | přijato, zapracováno (A2, VIII-B) |
| P2-a (C0) | Dvě pravděpodobné vstupní chyby po návratu z Planetária (skryté tlačítko; zaseknuté `_touches`); `changed` bez odběratele | přijato; samostatné C0 hned po VIII-B, „staticky doloženo, nereprodukováno“ |
| P2-b (A1) | Řetězce `world._a._b` = 3 vč. `scripts/playground.gd:173`; 863/867 hran; C3 kontrola geometrie očí; C4 zachovat blokující kontrakt | přijato, zapracováno vč. JSON a cílů |
| P2-c (A5) | Neon přes Antigravity; před VIII-F ověřit tokeny/počty požadavků z transkriptů; fixovat klienta/model/effort/cache; porovnávat jen v rámci klienta a role; úspory = hypotézy; střední úlohu zmrazit před oběma rameny | přijato, zapracováno (A5) |
| P2-d (A3) | LPT @4 = 99,09 s, sjednotit základnu; příkazy `-Jobs 3/4` a podmínky modelu; release Full na `33fc1e11` (jen dokumentace); cíle ověřit až na skupinách a skutečném LPT | přijato, zapracováno (A3) |
| P3 | T5 interní volání místo „veřejné API“; JSON poznámka → odkaz na hotové měření; odstranit prázdný řádek v testovacím JSON | přijato, zapracováno (A5, JSONy, `git diff --check` čistý) |

Cílené re-review (diff `cc6e3794..7ada4a03`): obě P1 uzavřeny, audit použitelný pro VIII-B–F. Zbylé nálezy P2/P3 jsou formulační a zapracované v tomto commitu; další kolo review vedoucí nevyžádal (bez věcného dopadu, diff zkontroloval vedoucí sám).

## Spotřeba agentů VIII-A

Stav k 10:32, před re-review. Metriky různých poskytovatelů nejsou vzájemně srovnatelné; procenta kvót jsou celá čísla za sdílené účty, ne za tento úkol.

| Role | Údaje |
|---|---|
| Vedoucí Claude Opus 5.5 High (Claude Code JSONL, dedup. podle `message.id`) | 29 požadavků, 36 volání nástrojů; vstup bez cache 56, cache write 153 563, cache read 2 889 967, výstup 38 134; 3 delegační vlny; kvóta Claude týden 33 → 34 % |
| Pracovník Muse Ember 1.1 Max | 5 vláken (audit, měření, 3 piloty), 4 kola zadání vč. této korekce; tokeny nedostupné; kvóta Muse týden 18 → 20 %, 5h +5 p. b.; časy v pilotech/reportech (audit asi 20 min, měření asi 20 min + doplnění) |
| Reviewer GPT-6.2 Sol Medium (Codex) | 2 kola (review + cílené re-review); tokeny v Relay nedostupné; kvóta Codex týden 66 → 67 %, 5h 7 → 14 % (účet sdílený) |

## Otevřené otázky a neověřené oblasti

- **Git tagy:** repo nemá žádné (release commity jsou jen v dokumentech a `CHANGELOG.md`). Založení tagů by ulehčilo určení verzí přesněji než hledání v logu, ale tag vyžaduje výslovný souhlas uživatele — eviduji jako otázku pro uživatele, ne jako úkol okénka.
- Uzavřeno review: `_explorer_ended` (`scripts/view3d/view_mode.gd:723-726`) obnoví výběr kabiny a odloženě Android Back (`:1381-1384`); odběratel signálu `changed` nebyl nalezen a režim i subjekt se při návratu zachovají, takže chybějící `changed` chyby C0 nevysvětluje ani neopraví. Chyby opraví C0; C1 pak zachová toto ověřené chování (vč. regresních kontrol z C0) a dořeší vyčištění stavu vstupu a viditelnosti HUD.
- Proč `ARCHITECTURE.md:18` tvrdí 1 054 `world._*`, když audit měří 1 136? Sjednotit definici v C2 (VIII-B).
- Tokeny pracovníka Muse jsou v této relaci nedostupné; kde Muse ukládá per-thread záznamy, jsem neověřoval. Sběrač VIII-E/F to musí zjistit, jinak zůstane „nedostupné“.
- Fáze Venuše/Merkuru ve `standard` fallbacku ([PLAN.md](../PLAN.md):29) potřebuje před zadáním průzkum bakeru `scripts/view3d/planet_layer.gd:463`.
- Skutečný běh Full s LPT, časy skupin `view` a čistého astronomického bloku — k ověření ve VIII-D. Pět workerů je jen model: runner je odmítá (`tests/run.ps1:8`, strop 4).

## VIII-B – výsledky

- **Výchozí revize:** větev `maintenance/viii-b-ai-context` z `origin/main` (`1e397f7d063a5d38dfbf3206f733d4f182f10278`): ověřeno `git rev-parse HEAD` = báze a `git merge-base --is-ancestor` = ano; Relay větev přejmenována z `relay/kol-…` na `maintenance/viii-b-ai-context`. Jen dokumentace, herní testy se záměrně nespouštěly; produkční kód, testy ani nástroje se neměnily.
- **Commity:** `ae9bb970` (konsolidace instrukcí + historie + PC rozlišení), `712af2b8` (mapa pravidel), `2b28697d` (ARCHITECTURE C2), `13a92ce9` (VIII-E body + tato sekce); navrch zapracováno review Sol (P2/P3, bez P1) v následujících commitech. Větev pushnuta (`origin/maintenance/viii-b-ai-context`, `b0c1315a`); po schválení uživatelem sloučena do `main` (viz závěr sekce); verze ani tag se neměnily.

### Metriky (bajty na disku)

Srovnání **stejnou metodikou** (původní výřezy pracovníka aplikované na nový text) odděluji od **nového rozsahu čtení** (povinné části po VIII-B vč. review oprav):

| Metrika | Před (1e397f7d) | Po VIII-B vč. review | Cíl |
|---|---:|---:|---:|
| **Vedoucí** (`AGENTS.md`+`CLAUDE.md`+`work/ai-workflow.md`) | 31 723 B (7 734 + 524 + 23 465) | **22 543 B** (7 910 + 594 + 14 039) | ≲ 22 000 B — překročen o 543 B, viz rozhodnutí |
| **Pracovník — stejná metodika** (`AGENTS.md` + §2.7–8 + celý §3.7 + jádro §3.8) | 10 065 B (7 734 + 374 + 1 434 + 523) | **10 081 B** (7 910 + 321 + 1 423 + 427) | srovnávací |
| **Pracovník — nový rozsah čtení** (výřezy níže) | — (nově definováno) | **10 730 B** (7 910 + 321 + 751 + 427 + 1 206 + 115) | ≲ 9 300 B — nesplněn, viz rozhodnutí |
| `ARCHITECTURE.md` (podmíněně, mimo obě metriky) | 23 146 B | 27 079 B | — |

Výřezy nového rozsahu (řádky `work/ai-workflow.md` po review opravách, každý řádek vč. LF): (a) §2 body 7–8, ř. 42–43 = 321 B; (b) §3.7 „Zadání“/„Výchozí revize“/„Izolace“ (ř. 82, 83, 85) = 751 B (celý §3.7 ř. 80–88 = 1 423 B; zbytek §3.7 je povinností vedoucího); (c) §3.8 úvod ř. 89–93 = 427 B; (d) §3.8 „Praktické závěry — pro pracovníka i vedoucího“ ř. 94–102 = 1 206 B; (e) §3.9 odrážka `message_lead`, ř. 113 = 115 B. Původní výřez na konsolidovaném textu před review opravami dával 9 708 B; po vrácení pravidel je stejná metodika 10 081 B (většinu nárůstu tvoří rozšířený povinný výčet částí v `AGENTS.md` ř. 5).

**Dodatek po ověření Muse (+304 B v `work/ai-workflow.md` §3.7):** vedoucí **22 847 B** (7 910 + 594 + 14 343), nový rozsah čtení pracovníka asi **11 034 B** (10 730 + 304; v Claude Code vč. `CLAUDE.md` asi 11 628 B). Uživatel velikosti 22 543 B / 10 730 B před tímto dodatkem schválil; dodatek je pravidlo za nález ověření, ne mechanický růst.

### Co který klient/role dostane

Podle chování klientů z Maintenance II (v VIII-B znovu nespuštěno): Claude Code, Codex a Antigravity načítají automaticky dle II-B ověřeno (Claude `CLAUDE.md` vč. `@AGENTS.md`, ostatní `AGENTS.md`); Muse: v II-B neověřen; **VIII-B ověřila, že Muse `AGENTS.md` automaticky nenačítá** (viz „Ověření načítání Muse“) — pravidla se k pracovníkovi Muse dostanou jen přes zadání. `work/ai-workflow.md` se automaticky nenačítá nikdy — visí na něm povinnost z `AGENTS.md` úvodu: vedoucí celý před volbou modelu/delegováním/prvním zásahem, pracovník před prací výřezy (a) až (e) výše. Klientský součet pro pracovníka v Claude Code (nový rozsah + `CLAUDE.md` 594 B) činí 11 324 B. `ARCHITECTURE.md` a `docs/dev/*.md` se načítají podmíněně před příslušnou akcí podle tabulky v `AGENTS.md`. Historie a [mapa pravidel](ai-rules-map.md) se automaticky nenačítají. Pozorované omezení z II-B trvá: Antigravity po přesunu vlákna z hlavního checkoutu (`move_to_worktree`) může načíst `AGENTS.md` dvakrát (hlavní checkout + worktree) — nová vlákna přes `start_threads(worktree: true)` tím netrpí.

### Hlavní změny a rozhodnutí

- **Konsolidace:** zrušeny odrážky rolí v §1 (zůstala tabulka), příběhy Sky II/IV, benchmark kolotoče, stavy předplatných, detaily kvót Antigravity a podrobná fallback tabulka přesunuty do nové nepovinné [work/ai-workflow-history.md](ai-workflow-history.md) s daty a omezeními; fallback zůstal jako 3 principy v §3.6. PC rozlišení zařízení přesunuto do [docs/dev/android-perf.md](../docs/dev/android-perf.md), v ai-workflow zůstal odkaz. DeepSeek řádky odstraněny; stačí podmíněná věta „po skončení předplatného vynech“ (§1, konec OpenCode Go 17. 12. 2026).
- **Sestava bez rozporů:** obě věty „Sol je výchozí vedoucí“ odstraněny; jediná výchozí sestava je Neon Medium (High u komplexnějších) / Ember Max / Sol Medium reviewer (§1, §3.1). Duplicity AGENTS↔ai-workflow zrušeny ve prospěch jednoho zdroje (seznam „Vždy deleguj“ jen v `AGENTS.md`, sestava jen v ai-workflow; odkazy oběma směry). `CLAUDE.md` opraven (odkaz na seznam) a zkrácen.
- **Eskalace sjednocena na jednu větu** v §3.8 (spouštěče: nejasná příčina, zásah do společné architektury, nelze ověřit, po dvou cílených iteracích přetrvává; geometrie/matematika/rizika včas na Opus/Sol/Neon High, i když Medium nestačí); staré „tři pokusy“ zůstávají jen jako označená historie. V povinném kontextu zůstaly normativní závěry: měřitelná kritéria, hotovo = commit + testy, ověření stavu vedoucím, rendery + limit iterací, async souběhy, zjednodušení místo záplat, A/B `-Jobs 1`, měření A7 rozložené v čase, zákaz `--headless` pro capture, ověření diffu po pádu. **Žádné závazné pravidlo se neztratilo** — viz [mapu zachování pravidel](ai-rules-map.md) (77 pravidel R01–R77, každé v povinném umístění).
- **Výchozí revize (nové pravidlo):** `git fetch` + ověř `origin/main`, větev a SHA explicitně v zadání, ověř skutečný `HEAD` worktree, při převzetí diff proti `merge-base`, při neshodě bezpečná náprava bez destruktivního resetu (`work/ai-workflow.md` §3.7; krátce `AGENTS.md`). Důvod (lokální `main` o 73 commitů pozadu při VIII-A, Relay zakládá worktree z lokálního HEAD) je v historii.
- **Údržba instrukcí (nové pravidlo):** zkušenost nejdřív do historie a do existujícího pravidla, ne nový odstavec; při změně instrukcí změřit obě metriky a uvést je sem (§4 ai-workflow).
- **ARCHITECTURE C2:** mapa `main.gd` přepsána z rozsahů řádků na názvy funkcí (7 680 řádků, 340 funkcí ověřeno); definice metriky `world._*` zapsána a hodnoty přeměřeny vlastním grepem bez komentářů/řetězců (1 136/48 v `scripts/`, 2 180/36 v `tests/` — totéž číslo jako audit VIII-A; dřívějších 1 054/47 označeno za neplatné); `world_store.VERSION := 43` ověřeno v kódu (`scripts/world_store.gd:35`); doplněna orientace Planetárium/dalekohled a navigační řádky „produkční soubor + test“ pro oblohu.
- **Rozhodnutí k rozpočtům:** cíl pracovníka 9 300 B **nesplněn jako rozhodnutí** (nový rozsah 10 730 B) a cíl vedoucího ≲22 000 B po review opravách překročen o 543 B (22 543 B). Důvod: review Sol (bez P1) vrátilo pravidla, jejichž vynechání vadilo (spouštěče eskalace, fallback reviewera, výčet povinných částí vč. `message_lead`, kontroly `results.json`); do povinného výřezu navíc patří výchozí-revize pravidlo a normativní závěry. Další rez je jen za cenu ztráty závazných pravidel („rozpočet, ne důvod mazat“), proto úplnost pravidel dostala přednost před oběma čísly; stejnou metodikou pracovník téměř stojí (10 065 → 10 081 B).
- **Neověřeno / rizika:** herní testy ani zařízení neběžely (čistá dokumentace, dle zadání); načítání klienty Claude Code/Codex/Antigravity v VIII-B znovu neměřeno (odkaz na II-B), Muse viz níže; historie a mapa se automaticky nenačítají — hrozí, že je agent bez odkazu z povinného textu nenajde (proto odkazy v §4 ai-workflow a v této sekci). Zbývající `world._*` dluh (1 136) se dokumentací nesnižuje; patří do VIII-C/VIII-D.

### Nezávislé review VIII-B

Reviewer GPT-6.2 Sol Medium (Codex, `readOnly: true`) nad `13a92ce9`: **P1 žádné**; 3× P2 (pracovníkovy povinné části a výchozí revize nebyly v `AGENTS.md` vymezeny; sjednocená eskalace ztratila spouštěče nejasná příčina / sdílená architektura / nelze ověřit; fallback reviewera ztratil podmínky nezávislosti a opakované review) a několik P3 (zkrácené provozní věty, nepřesné řádky mapy R37/R64/R67, předčasné pravidlo OpenCode Go, špatný profil `sky_voice_checks` v `ARCHITECTURE.md`, metodika metrik). Ověřil: metriky, `Main` 7 680 ř. / 340 funkcí, `WorldStore.VERSION = 43`, `world._*` 1 136/48 a 2 180/36, `git diff --check`, odkazy, zachované pravidla a reference `6057a3e`. Všechny nálezy zapracovány (`e042297d`, `0206d010`); vedoucí zkontroloval opravy sám (diff, metriky přepočítané `wc -c`, `AGENTS.md:5`, eskalace a fallback v `work/ai-workflow.md`), další kolo Sol nevyžádal (opravy vracejí původní zněni pravidel, bez nové logiky).

### Kontrolní otázky (5)

Pět otázek z Maintenance II (spouštěč `work/ai-workflow.md`, `-KeepInstalled`/`-Device`, P95 limity A7/G73, spouštěče `release-and-hygiene.md` a `ARCHITECTURE.md`): odpovědi jsou všechny v automaticky načteném `AGENTS.md` (ř. 5, 13–17, 41, 57, 59) nebo v tabulce spouštěčů. Ověřeno čtením textu; živý běh viz „Ověření načítání Muse“ (jen Muse; ostatní klienty neověřeny znovu).

### Ověření načítání Muse (2026-12-15)

Čerstvé izolované vlákno Muse Ember 1.1 Max (`worktree: true`) nad detached `b0c1315a`, pět otázek z II-B + otázka na výchozí revizi, bez předání odpovědí a bez čtení souborů. **Výsledek: ve dvou během (1× `readOnly`, 1× zápisový režim) neměl klient projektové instrukce v automatickém kontextu** a na otázky 1–6a neodpověděl z instrukcí; v `readOnly` režimu navíc shell odmítl i `git rev-parse` (`deny_unmatched`). V zápisovém běhu `git rev-parse`/`log` fungoval a ukázal HEAD `b0c1315a` na správné bázi, ale vlákno nevědělo, s čím ho porovnat. **Důsledek a oprava:** pravidla se k pracovníkovi Muse dostanou jen přes zadání; do `work/ai-workflow.md` §3.7 „Zadání“ (a mapy R52) přibylo pravidlo, že zadání Muse začíná pokynem přečíst `AGENTS.md` a povinné části workflow (ověřeno v praxi: pracovník VIII-B tak pravidla četl). Opravu ověřilo třetí vlákno (zadání začínalo pokynem přečíst `AGENTS.md` a povinné části; HEAD `e5f4eb2b`): všech šest odpovědí správně se zdroji (`AGENTS.md:5,14,17,41,57,59,63`, `work/ai-workflow.md` §3.7), vč. kroků výchozí revize; vlákno samo upozornilo, že v zadání nebylo přidělené SHA (záměrně vynecháno v testu, takže porovnání nešlo provést — pravidlo se tím potvrdilo). **Neověřeno:** načítání ostatních klientů v VIII-B znovu neměřeno (platí II-B); Muse v `readOnly` režimu neumožnil ani `git rev-parse` — review a ověřování přes Muse tedy dělat v zápisovém worktree vlákně se zákazem zápisu v zadání.

### Spotřeba agentů VIII-B

| Role | Údaje |
|---|---|
| Vedoucí Claude Sonnet 5.5 (Claude Code) | tokeny nedostupné v relaci; ~15 volání nástrojů, 2 delegace + 1 oprava; kvóta Claude týden 35 % na začátku |
| Pracovník Muse Ember 1.1 Max | 1 vlákno, 2 kola (zadání + oprava review); tokeny nedostupné; práce asi 70 min + oprava; kvóta Muse týden 20 % na začátku |
| Reviewer GPT-6.2 Sol Medium | 1 kolo; tokeny nedostupné; kvóta Codex týden 67 % na začátku (sdílený účet) |

Konečné delty kvót nezměřeny (neopakovaný dotaz `usage_limits`).

## VIII-C0 – Planetarium bugfix (výsledky)

Větev `maintenance/viii-c0-planetarium-fixes`, základ `origin/main` = `96bef814` (ověřeno `git fetch` před etapou i `HEAD` worktree pracovníka). Kódové commity: `6230a619` (obě chyby), `ce0fe049` (nález review 1), `13d3e6a7` (nález review 2). Sestava: vedoucí Claude Sonnet 5.5, pracovník Muse Ember 1.1 Max, reviewer GPT-6.2 Sol Medium (`readOnly`).

**Reprodukce a příčiny (obě potvrzeny regresními testy, které před opravou selhaly):**

1. Skryté „Vrátit pohled dopředu“: `_explorer_started()` skrývá HUD včetně `_look_reset`; `SkyExplorer.exit(restore=true)` vrací `mode` přímo bez `set_mode`, jediné nastavení `_look_reset.visible` bylo v `set_mode`. Ostatní HUD prvky (výběr vozidla, chase, turn, rychlost, auto, bird/cab, env) se obnovovaly správně už před opravou přes `_refresh_cab_picker()`/`_resize()`/`_update_env_panel()`.
2. Zaseknuté `ViewMode._touches`: prst držený na kameře kabiny, druhý prst otevře Planetárium; uvolnění prvního prstu uvnitř Planetária spotřebuje `SkyExplorer.handle_input`, takže do `_gesture` nikdy nedojde a záznam v `_touches` zůstane; další stisk jiným indexem pak narazí na `mode == CAB and not _touches.is_empty()` a kamera se neotáčí. Dalekohled má vlastní `_touches` a čistil se správně už před opravou.
3. Nález review (stejná sekvence, existoval už na základu): vstupní hvězda párovala stisk s libovolným uvolněním, takže uvolnění jiného prstu spotřebovala, Planetárium se neotevřelo a `_touches` zůstalo zaseknuté.

**Opravy (minimální, bez snapshot/restore API kamery – to zůstává C1):**

- `scripts/view3d/view_mode.gd`: `_explorer_ended()` nastaví `_look_reset.visible = mode == CAB`; `_explorer_started()` zahodí gesto `ViewMode` (`_touches`, `_drag_mouse`, `_tap_possible`, `_tap_snapshot`, `_hud_pointer`, `_hud_button`). Prst držený přes celou relaci a zvednutý až po návratu je neznámý index a ignoruje se (stejná sémantika jako u cab pickeru).
- `scripts/view3d/sky_explorer.gd` (`_handle_entry`): stisk hvězdy si pamatuje svého ukazatele (`_entry_pointer`, myš -1), uvolnění jiného ukazatele nespotřebuje; čekající stisk se zapomene při skrytí hvězdy a při novém stisku téhož ukazatele mimo hvězdu; uvolnění s `canceled` Planetárium neotevře.

**Regresní testy** (`tests/view_test.gd`, `_sky_explorer_checks` a `_sky_explorer_cab_checks`, události přes `root.push_input()`; mají zůstat zachovány pro C1 a dělení sady ve VIII-D): viditelnost a funkce `_look_reset` po návratu (kabina i krajina), vstup uvolní držený prst, žádný zaseknutý prst `ViewMode`, další dotyk otáčí kabinou po návratu, opakovaný vstup/výstup, dalekohled, Android Zpět včetně prstu drženého přes Zpět, FOV a sledované vozidlo, opačné pořadí uvolnění prstů, skrytá hvězda, `canceled` uvolnění. Před opravou: 17 unikátních selhání v prvním kole, další kontroly selhaly v kolech review (opačné pořadí uvolnění, skrytá hvězda); po opravě všechny nové kontroly procházejí.

**Ověření (PC, Godot 4.7.2 headless):** sada `view` 10 648 kontrol; Full `-Jobs 1 -TimeoutSeconds 600` na `13d3e6a7`: 13 z 14 sad PASS (`play_traffic`, `play_roads`, `advanced_play`, `play_world`, `world_store`, `zoom`, `track_connections`, `continuous_erasing`, `erasing`, `building`, `station_placement`, `loading`, `world_input`). `view` má jediné selhání: časová kontrola `sun+moon state pair stays fast` (324,1 µs proti cíli < 50 µs „in release“ v debug buildu); před opravou naměřeno shodně (325,0 µs), kód měření změna nezasahuje, takže jde o prostředí. Při výchozích limitech přetekly `play_world`/`world_store` (pomalý stroj), s limitem 600 s procházejí. První pokus o Full jsem zahodil (kontaminovaný: souběžně se zápisem pracovníka do stromu).

**Zařízení:** přes SDK `adb` byl dostupný Galaxy Tab A7 (SM-T500, `R9TR30LB53J`), na něm se nic nenainstalovalo ani neměřilo: repo nemá skript dotykových scénářů pro tuto chybu, `adb shell input` neumí dvouprstý dotyk a instalace hry na tablet s Family Linkem by byla nesouvisející zásah. **Fyzické ověření uživatelem zůstává otevřené** (kabina → hvězda druhým prstem při držení prvního → návrat → další dotyk; tlačítko „Vrátit pohled dopředu“ po návratu; dalekohled; Android Zpět). Automatizovaná simulace událostí ho nenahrazuje.

**Review Sol Medium (3 kola, statické, testy nespouštěl):** (1) důležité – hvězda spotřebuje uvolnění cizího prstu, drobné – chybí varianta s prstem drženým přes Zpět → opraveno `ce0fe049`; (2) důležité – stisk hvězdy zarmovaný při skrytí hvězdy (panel Prostředí), drobné – `canceled` uvolnění otevře Planetárium → opraveno `13d3e6a7` (pracovník: už jen minimálně, další okraje zdokumentovat); (3) cílené re-review `ce0fe049..13d3e6a7`: bez závažných nálezů. Zbylé drobné (existovaly už na základu, převedeno do `PLAN.md`): stisk `pressed=true` + `canceled=true` může hvězdu zarmovat, druhý prst na hvězdě převezme čekající stisk prvního; testy skrytí hvězdy a `canceled` neizolují každý reset samostatně.

**Spotřeba agentů:** vedoucí Claude Sonnet 5.5 (Claude Code) – tokeny nedostupné v relaci; kvóta Claude týden 36 → 36 %. Pracovník Muse Ember 1.1 Max – 1 vlákno, 3 zadání (původní + 2 kola review; první kolo skončilo předčasně s příslibem a vyžádalo připomenutí §3.8), asi 75 min; tokeny nedostupné; kvóta Muse týden 21 → 22 %, 5h 3 → 4 %. Reviewer GPT-6.2 Sol Medium – 1 vlákno, 3 kola; tokeny nedostupné; kvóta Codex týden 68 → 69 %, 5h 0 → 7 % (sdílený účet). Metriky poskytovatelů nejsou srovnatelné.

**Poučení pro workflow:** (a) „Full“ ve stejném stromu, kam pracovník ještě píše, je neplatný; běh spouštět až nad commitnutým stavem. (b) Zastavení běhu `tests/run.ps1` vyžaduje ukončit celý strom procesů (zabití jen Godotu runner nezastaví). (c) Pracovník Muse ukončil první tah s příslibem; připomenutí „hotovo = commit + testy v témže tahu“ pomohlo.

## VIII-D – Testing Productivity (výsledky)

Větev `maintenance/viii-d-testing-productivity`, základ `origin/main` = `53a7f57d` (po sloučení C0; `HEAD` worktree pracovníka ověřen). Kódové commity: `41a6b23a` (manifest, provenance, časy skupin), `534af74f`/`119a5579` (dělení `view`), `aac15311`–`68ae94f4` (normalizace, LPT, měření, timeouty), `0dcca1f2` (opravy review). Sestava: vedoucí Claude Sonnet 5.5, pracovník **DeepSeek V4.1 Flash 1214 (`opencode-go/deepseek-v4.1-flash`, reasoning max)**, reviewer GPT-6.2 Sol Medium (`readOnly`, 2 kola). Produkční kód (`scripts/`) beze změny.

**Struktura sad a profilů.** `view` (monolit ~6 900 řádků) → `view_core` (základní 3D, synchronizace; 714 kontrol), `view_ui` (UI, dotyk, kamery; 861), `astronomy` (astronomie, Planetárium, dalekohled; 4 369), `view_models` (postavičky, animace, LOD; 4 521, `character_lod_checks` ~77 s je nedělitelný), `view_cache` (cache, culling, výkonové invarianty bez časových limitů; 179), `perf_timing` (časové limity; 6) nad společnou bází `tests/view_suite_base.gd`. `tests/view_test.gd` zůstal jen jako ruční vizuální/diagnostický vstup. Profily: `Full` (18 sad), `UI` (`world_input`, `building` + všech pět sad z `view`), nový `Astronomy` (`astronomy`), nový `Performance` (`perf_timing`, mimo Full/UI/Astronomy). Řazení v profilech je LPT podle měření 2026-12-15 (údržbová hodnota).

**Pokrytí.** Manifest `check-manifest-53a7f57d.json` (16 641 kontrol po C0) vs. po dělení: 0 chybějících, 0 změněných; nové jsou právě 2 funkční kontroly chodníků (viz níže); 136/136 podpisů `group-start`/`group-end` fixtur shodných; příkaz a výsledek v `work/testing-productivity/split-diff-534af74f.md`. Regresní kontroly C0 (`astronomy_test.gd`, těla beze změny) zachovány. **Poučení z review:** manifest sleduje *labely* provedených kontrol, ne obsah jejich podmínek. Při přesunu 6 časových kontrol do `perf_timing` odešly z Full i dvě funkční podmínky (triangulovatelnost hustých chodníků, limit buněk indexů) ukryté v kombinovaných kontrolách; manifest to neukázal, odhalilo to až review Sol. Opraveno rozdělením na funkční kontroly ve `view_cache` a časové v `perf_timing` (Full 16 635 → 16 637). Při příštím přesunu kontrol proto porovnávat i podmínky (diff těl `_check`), ne jen labely.

**Provenance a runner.** `results.json` nese `Commit`, `Dirty`, `DiffHash` (včetně obsahu nesledovaných souborů), `StartedAt`, `GodotVersion`, skutečný `Timeout` sady a `StartOffsetSeconds`/`EndOffsetSeconds`/`Worker`/`Order`. Po timeoutu runner ukončí celý strom procesů (`Stop-GodotProcessTree`, `taskkill /T`), sadu vyhlásí FAIL a při neúspěšném ukončení nikdy nevykáže PASS.

**Časové kontroly (`sun+moon` aj.).** Šest hardwarově závislých kontrol odešlo do `perf_timing`/profilu `Performance` s původními limity (`sun+moon` < 50 µs „in release“ aj.); Full je tak funkčně zelený. Na tomto PC v debug buildu `Performance` selhává (`sun+moon` ~250–330 µs; planety kolem hranice 1 ms). Release limity nejsou ověřené: exportní release template (`4.7.2.stable/windows_release_x86_64_console.exe`) odmítá `--path` (`disable_path_overrides=no`); ověření vyžaduje vlastní release build s path overrides nebo exportovaný PCK. Podmínky v `docs/dev/testing.md`.

**Časy (tento PC, sekvenčně, `-TimeoutSeconds 600`, tabulka a JSONy v `work/testing-productivity/`; historická baseline z jiného stroje 130,8/116,8/82,5 s se přímo nesrovnává).**

| Konfigurace | Baseline `53a7f57d` | Nová revize, LPT | Změna |
|---|---:|---:|---:|
| Full @3 | 372,7 s (2×) | 396,8 s (2×) | **+6,5 %** |
| Full @4 | 298,0 s (1×) | 301,2 s (1×) | **+1,1 %** |
| UI @3 | 203,2 s | 146,7 s | **−27,8 %** |
| Play @3 | 217,4 s | 219,7 s | +1,0 % |
| `view` vs. `astronomy` | 199,8 s (`view` @1) | 49,1 s (Astronomy @3) | −75,4 % |

LPT proti starému pořadí nové revize: Full @3 −2,4 %, Full @4 −8,9 %, UI @3 −19,4 %. **Cíle nebyly naplněny:** Full −15–25 % ne (dělení přidalo ~7–8 % práce na startech 5 nových sad; Full je při 3 workerech vázán součtem práce, využití 97,5 %), cílené −30–50 % jen částečně (UI −27,8 %; Astronomy je nový cílený profil ~49 s místo celého `view`). Doporučení: `-Jobs 3` pro běžnou souběžnou práci agentů, `-Jobs 4` pro samostatný plný běh (Full @4 ~24 % rychlejší než @3). `play_traffic` (~220 s) se nedělí: u Full @3/@4 je limitem součet práce (využití 97,5/96,6 %), dělení by přidalo ~15 s režie. Poznámka: kritická cesta v tabulkách je poslední konec sady a sama nedokazuje, že dělení nepomůže; závěr stojí na využití workerů.

**Timeouty** sjednoceny s runnerem (pravidlo ≈ 3× měřený čas `-Jobs 1` na tomto pomalém stroji; zvýšení jen tam, kde je doloženo překročení už na baseline: `play_world` 90 → 300, `world_store` 60 → 210, `world_input` 60 → 180; `view_models` 300, ostatní nové sady 60–180 s; `docs/dev/testing.md` odpovídá runneru). Bez plošného zvýšení; `building` (~83 s proti 90 s) je těsný.

**Finální ověření na čistém `0dcca1f2`** (`Dirty=false`): `Full -Jobs 3 -TimeoutSeconds 600` 16 637 kontrol, 0 neúspěšných sad, 394,3 s; `UI` 11 953 / 0 (140,2 s); `Astronomy` 4 369 / 0 (50,3 s); `Performance` 6 kontrol, 1 očekávaný debug časový fail (`sun+moon` 329,6 µs proti limitu 250 µs; tzn. profil `Performance` v debug buildu zelený není a zelený být nemá, viz výše). Acceptance „Full, UI, Astronomy bez selhání“ splněna na tomto PC s `-TimeoutSeconds 600` (výchozí limity jsou po sjednocení nastaveny podle tohoto stroje; výchozí běh Full nebyl samostatně opakován).

**Review Sol Medium (2 kola, statické, testy nespouštěl):** (1) 3 důležité – funkční podmínky chodníků odešly z Full (opraveno), ukončení stromu po timeoutu zahazuje výsledek a může zabít cizí proces (opraveno: příznak timeoutu, bounded retry, ověřený čas vzniku), provenance volala git z jiného adresáře a `DiffHash` ignoroval obsah nesledovaných souborů (opraveno); 2 drobné (ordinal slovníky a `-AllowFixtureChanges`, podpis fixtury při vypnutém manifestu) opraveny. (2) cílené re-review `68ae94f4..0dcca1f2`: pokrytí chodníků potvrzeno, 2 důležité a 2 drobné zbytky, převedeno do VIII-E (nezpracováno ve VIII-D, aby se etapa nerozšiřovala): ukončení potomků po zániku kořene runneru (`tests/godot-import.ps1:273`, `tests/run.ps1:319`; úplné ověřování a úklid známých potomků po skončení kořene); manifest nástroj porovnává skupiny jen přítomností labelu (ne četností) a stejnojmenné fixtury různých sad sdílejí klíč; `-AllowNewChecks` vypíná kontrolu souhrnných počtů; `DiffHash` při zamčeném souboru má vrátit „nedostupný“, ne ukončit runner. **Složený manifest** `check-manifest-534af74f.json` (přeměřené `view_cache`/`perf_timing`, 17 sad z uložených manifestů téhož testovacího kódu) je inventář kontrol s původem po sadách, ne důkaz shodného běhu: u `play_*` a `world_store` odpadl opakovaný `WorldStore.capture`, takže časování a výsledky se mohly lišit; skutečné běhy jsou v `phase3-measurements/` a v Full/UI/Astronomy výše.

**Otevřená rizika:** flaky `view_models` (`character_lod_checks.gd:5449`, wish-bubble, 1× ze 3 samostatných běhů, na baseline 1 běh prošel – původ neprokázán ani vyloučen); release limity `Performance` neověřeny; LPT pořadí je vázané na tento stroj; `building` těsně pod limitem; ruční vizuální režimy `view_test.gd` jen parse-check.

**Spotřeba agentů:** vedoucí Claude Sonnet 5.5 (Claude Code) – tokeny nedostupné; kvóta Claude týden 36 → 38 %. Pracovník DeepSeek – 1 vlákno, 6 zadání/pokynů, ~6,5 h wall (z toho většinu testy a měření), tokeny nedostupné, OpenCode Go (kvóta na začátku neměřena): na konci session 1 %, týden 3 %, měsíc 83 % (konec předplatného 17. 12. 2026 22:25). Reviewer Sol Medium – 1 vlákno, 2 kola, kvóta Codex týden 69 → 71 %, 5h 0 → 9 %. Hodnocení DeepSeeku viz [work/ai-workflow-evidence.md](ai-workflow-evidence.md).

### VIII-D-close - doplnění po review

Větev `maintenance/viii-d-close` z přesné báze `0426a68c` (větev `maintenance/viii-d-testing-productivity` byla obsazená jiným worktree, vedoucí schválil novou větev a integraci sloučením). Produkční kód se neměnil.

- **Strom procesů (`tests/godot-import.ps1`, `tests/run.ps1`):** každý spuštěný Godot proces (sady i import) dostane Win32 job objekt s `KILL_ON_JOB_CLOSE`, takže zavření handleru při dokončení, timeoutu, výjimce, přerušení (`finally`) nebo násilném zabití runneru ukončí celý strom včetně potomků po zániku kořene. Fallback bez jobu používá `taskkill /T /F` a prohledání rodičovského řetězce i po zániku kořene (ověřený čas vzniku, horní mez času ukončení kořene proti recyklaci PID); `finally` už nevynechává kořeny, které mezitím skončily. `tests/test-godot-import.ps1` rozšířen na 36 assertionů (osiřelý potomek a vnuk po zániku kořene, zavření jobu u živého stromu). Ověřeno: `loading -TimeoutSeconds 1` skončil timeoutem bez zbytkového Godotu, `loading -Jobs 1` 50 kontrol PASS, násilné zabití runneru během `view_core` ukončilo i jeho Godot proces (job).
- **Manifest comparer (`tools/test-manifest.ps1`):** identita kontroly je `(sada, skupina, stav fixtury, normalizovaný label)`; stav fixtury je podpis `group-start` skupiny, jinak `suite-start` sady (`none` bez fixtur), klíč fixtury nese i sadu (`sada|stage|group|pořadí`). Přesun mezi skupinami nebo změna stavu fixtury se už nesčte do stejného labelu; změny skupin se hlásí včetně četností. `-AllowMoves` povolí přesun kontrol mezi sadami při shodném globálním multisetu (skupina, stav fixtury, label) a přesun celé skupiny mezi sady při shodném globálním multisetu fixtur; změny podpisů `group-start`/`group-end` zůstávají chybou. Formát `vlacky-check-manifest/1` se neměnil, starší manifesty bez fixtur/skupin jsou čitelné s náhradou (`none`/náhradní skupina). Přidán `tools/test-manifest-tool.ps1` (10 případů, 20 assertionů: duplicitní labely v různých skupinách/fixturách, přesun mezi skupinami i sady, chybějící/změněná fixtura, stejnojmenné fixtury různých sad, manifest bez fixtur). Ověřeno: `check-manifest-534af74f.json` proti sobě exit 0; původní příkaz baseline `53a7f57d` -> `534af74f` s `-AllowMoves -AllowFixtureChanges -AllowProfileChanges -AllowNewChecks` exit 0 (0 chybějících, 2 nové kontroly).
- **Flaky `view_models` (`work/testing-productivity/wish-bubble-flaky.md`):** 5 běhů `-Suite view_models -Jobs 1 -TimeoutSeconds 600` na čistém `01d30325`: 4× PASS, 1× FAIL, ale selhání bylo na jiné kontrole `character_lod_checks.gd:5673` ("A fresh challenger cannot evict young holders..."), ne wish-bubble. Příčina wish-bubble prokázána deterministickým probe: `Main._process` každých 0,4 s přepíše ručně vložený wish v prázdném světě na `""`, model se přestaví bez bubliny a `get_child(1)` spadne na řádcích 5441/5447. Test-only oprava: `world.set_process(false/true)` kolem ruční fixtury v `tests/character_lod_checks.gd`; po opravě 3/3 PASS (4521 kontrol). Nový flake na `:5673` zůstává otevřeným rizikem (příčina nezkoumána).
- **Finální ověření na čistém `92ef840d`** (`Dirty=false`): `Full -Jobs 3` 16 637 kontrol, 0 neúspěšných sad, 375,3 s (všech 18 sad PASS).

#### Kolo 2 (Sol review P2-1, P2-2, P2-3, P3)

- **P2-1 (`tests/run.ps1`, `tests/godot-import.ps1`):** proces se do jobu přiřazuje až po `Start-Process`, takže potomek vzniklý v mezeře před přiřazením může jobu uniknout; cleanup proto nyní po zavření jobu vždy ještě projde rodičovský řetězec a známé sledované potomky (run.ps1 po dokončení sady, import helper po normálním ukončení). Selhání přiřazení do jobu se hlásí varováním. Zůstává vědomá mez: runner násilně zabitý přesně v mezeře před přiřazením nemusí worker ukončit (bez jobu je úklid best-effort); zdokumentováno v `docs/dev/testing.md:19`. Testy: `tests/test-godot-import.ps1` 2i (potomek vzniklý před přiřazením do jobu unikne zavření jobu, úklid podle sledovaných potomků ho ukončí).
- **P2-2 (`tests/godot-import.ps1`):** `Get-GodotProcessTreeEntries` vrací explicitní stav `verified`/`unverified`; odmítnuté CIM/WMI čtení už není prázdný strom ani úspěšný úklid (`Stop-GodotProcessTree` vrátí `false`). Potomci se průběžně sledují rychlým Win32 snapshotem PIDů a časů vzniku (Toolhelp32) při běhu kořene, takže se najde i vnuk, jehož rodič už skončil; historické PIDy se při recyklaci nepletou s cizími procesy. No-job cesta je v dokumentaci označená jako best-effort. Testy: 2g (odmítnuté CIM/WMI -> `unverified`, nikoli úspěch), 2h (přírůstkové sledování vnuka po zániku mezičlánku); celkem 53 assertionů.
- **P2-3 (`tools/test-manifest.ps1`):** `-AllowMoves` přesune fixtury skupiny jen jako celý blok `group-start`/`group-end` se shodnými podpisy a jen spolu s přesunem kontrol skupiny z původní sady do nové (samotný `group-end` nebo přesun fixtur bez přesunu kontrol je chyba); změna výsledku pass/fail nebo počtů na nezměněném místě kontroly je vždy chyba. Staré manifesty zůstávají čitelné. Testy: `tools/test-manifest-tool.ps1` 12 případů / 24 assertionů (přidány 11 přesun jen `group-end`, 12 výměna pass/fail mezi sadami); příkaz baseline `53a7f57d` -> `534af74f` s původními přepínači stále exit 0.
- **P3 a dokumentace (`tests/test-godot-import.ps1`, `work/testing-productivity/wish-bubble-flaky.md`):** dětí hangujícího importu už není zakomentované (`#` odstraněno), potomek zapisuje heartbeat a test ověřuje, že před kill skutečně běžel (`pid` + počet heartbeatů). V `wish-bubble-flaky.md` odstraněn nepodložený odhad četnosti (5 opakování zachytilo 0 původních selhání; probe dokazuje jen mechanismus), doplněna zmínka o pozdějším `view.sync()` před závěrečnou kontrolou; flake `character_lod_checks.gd:5673` zůstává otevřený.
- **Ověření kola 2 na čistém `5328ed97`** (`Dirty=false`): `tests/test-godot-import.ps1` 53 assertionů PASS; `tools/test-manifest-tool.ps1` 24 assertionů PASS; `-Suite loading -Jobs 1` 50 kontrol PASS (5,45 s); násilné zabití runneru během `view_core` nezanechalo Godot proces; `Full -Jobs 3` 16 637 kontrol, 0 neúspěšných sad, 244,2 s (všech 18 sad PASS).

#### Kolo 3 (Sol review finální nálezy)

- **Import `finally`:** `Invoke-GodotImportCache` projde rodičovský řetězec a sledované potomky i při již ukončeném kořeni (dříve podmínka `-not HasExited` sweep přeskočila); dokumentováno v `docs/dev/testing.md`.
- **Chybějící čas vzniku kořene a recyklovaný PID:** snapshot s chybějícím/neshodným časem vzniku kořene vrací `unverified` (jak `Get-GodotProcessTreeEntries`, tak tracker); tracker přidá nové potomky jen pro živý rodičovský záznam s ověřenou identitou (shodný čas vzniku), ukončený sledovaný rodič ani recyklovaný PID nic nepřidá. Test 2j (chybějící čas vzniku → `unverified`) a 2k (negativní recyklace PID: cizí potomek po zaniklém rodiči se nepřevezme); `tests/test-godot-import.ps1` 59 assertionů.
- **Prázdná skupina v manifestu:** `-AllowMoves` už nepřesune osamocený `group-end` prázdné skupiny bez kontrol; prázdná skupina smí přesunout jen úplný blok `group-start`+`group-end`. Test 13 v `tools/test-manifest-tool.ps1` (13 případů, 26 assertionů); baseline `53a7f57d` -> `534af74f` s původními přepínači zůstává exit 0.
- **Ověření na čistém `be5a9c6c`** (`Dirty=false`): `tests/test-godot-import.ps1` 59 assertionů PASS; `tools/test-manifest-tool.ps1` 26 assertionů PASS; `Full -Jobs 3` 16 637 kontrol, 0 neúspěšných sad, všech 18 sad PASS, 150,4 s.

## VIII-E – Tooling & Automation (výsledky)

Větev `maintenance/viii-e-tooling-automation`, základ `origin/main` = `b9612c6264a2ce22078ca5325441460ce59ce692` (HEAD ověřen); E1/E2 kód a testy commit `a46d5d0a`, E3 kód, testy a návod commit `98bd6dac`, E4 kód, testy, workflow a dokumentace commit `c62047cb`. Zpracováno E1–E4; ostatní části VIII-E zůstávají pro další kola.

**E1 – Android benchmark reliability (`-ReuseInstalled`).** `tools/experiment-3d-android.ps1` už `-ReuseInstalled` nezakládá na jménu APK: `Get-InstalledApkEvidence` (`tools/android-common.ps1`) zjistí `adb shell pm path cz.vlacky.hra.benchmark`, přečte SHA-256 nainstalovaného `base.apk` přes `adb shell sha256sum` a při selhání ho stáhne přes `adb pull` do `%TEMP%\vlacky-*` a hashne lokálně (bez rootu; ověřeno na Galaxy Tab A7 s Androidem 12). Čistá rozhodovací funkce `Get-ApkReuseDecision` vrací `Reuse` (shodný SHA-256), `Install` (jiný hash nebo nenainstalovaný balíček → bezpečné `adb install --no-incremental -r`, uživatelská data zůstávají, po instalaci se hash znovu ověří) nebo `Fail` (nedostupný hash, chyba `pm path`, split APK – měření nepokračuje). `versionCode`/`versionName` jsou jen diagnostika, nikdy důkaz. Zachovány `-KeepInstalled`, explicitní `-Device` při více zařízeních, Family Link bez potlačení a zákaz odinstalace/`pm clear`; při rozdílném APK se instaluje jen balíček `cz.vlacky.hra.benchmark`. Negativní scénáře (rozdílný hash, stejný versionCode s jiným hashem, nedostupný hash, selhání adb/`pm path`, split APK, více zařízení bez `-Device`, pull fallback a úklid temp souboru) kryje `tools/test-benchmark-tools.ps1`. **Na zařízení (Galaxy Tab A7 `R9TR30LB53J`, Android 12, SDK adb):** read-only `pm path`, `sha256sum` i `pull` bez rootu fungují; `-Device R9TR30LB53J -Apk <pullnuté base.apk> -ReuseInstalled -KeepInstalled -Fixture demo -Profile tablet -NoScreenshots` proběhl s `Reuse` (provenance `verified`, `lastUpdateTime` balíčku nezměněn, normální hra nedotčena). Větev „jiný APK → instalace“ na zařízení záměrně neproběhla (kryjí ji testy a adb stuby; vyhýbáme se zbytečnému oznámení Family Linku) – otevřené ověření na tabletu.

**E2 – Provenience benchmarků a testů.** Sdílené `tools/provenance-common.ps1`, `tools/pc-benchmark-common.ps1` a rozšířený `tools/android-common.ps1`: `Get-SourceProvenance` (`Commit`, `Dirty`, `DiffHash`, `Status`, `Reason`; zamčený/nečitelný nesledovaný soubor nebo nedostupný git → `unverified` s důvodem, nikdy prázdný „úspěch“), `New-BenchmarkProvenance` a `Read-StoredProvenance`. Schéma `vlacky-benchmark-provenance/1` nese přesný commit, dirty flag a change hash, čas startu/konce, verzi Godotu, konfiguraci benchmarku, parametry zařízení/rendereru (Android `getprop` + GLES z `dumpsys SurfaceFlinger`, PC z reportu) a identitu APK (SHA-256, package, versionName, versionCode, průběh reuse/install); zdroj se snímá na začátku běhu. Android skripty (`experiment-3d-android.ps1`, `performance_android.ps1`, `character-walk-android.ps1`) vkládají `provenance` do položek `results.json`, `character-variants-android.ps1` do shrnutí; PC `experiment-3d.ps1` píše `provenance.json` vedle `pc-frame-comparison.json`, `character-variants-pc.ps1` do shrnutí. `tests/run.ps1` a `tools/measure-test-profiles.ps1` přidávají `ProvenanceStatus`/`ProvenanceReason` (a `DiffHash`); starší JSON bez markeru vrací `Read-StoredProvenance` jako `unknown` s důvodem, nikdy `verified`; poškozený/chybějící soubor je `unverified`. Testy: `tools/test-benchmark-tools.ps1` 74 assertionů (z toho zamčený soubor, nedostupný git, ne-repozitář, poškozená/chybějící provenance, staré JSON objektu/array/testů); test je nově zařazen do release workflow mezi testy nástrojů.

**Ověření nástrojů:** `tools/test-benchmark-tools.ps1` 74/74, `tools/test-android-tools.ps1` 113/113, `tools/test-manifest-tool.ps1` 26/26, `tests/test-godot-import.ps1` 59/59, `tools/test-release.ps1` 88/88; `-Suite loading -Jobs 1` 50 kontrol PASS s `ProvenanceStatus=verified` v `results.json`. **Finální `Full -Jobs 3` na čistém `6e7d9b4a`** (`Dirty=false`, `ProvenanceStatus=verified`): 16 637 kontrol, 0 neúspěšných sad, všech 18 sad PASS, 141,9 s. Dokumentace: `docs/dev/android-perf.md`, `docs/dev/testing.md`. Otevřené riziko: instalace jiného APK při `-ReuseInstalled` neověřena na fyzickém zařízení; `DiffHash` je krátký 12znakový SHA-256 jako v VIII-D; staré JSON se nepřepisují a zůstávají `unknown`.

### E3 – Reprodukční měřicí nástroje

Nástroje z %TEMP% (`vlacky-viii-audit*.py`, `vlacky-viii-audit*-out.txt`, VIII-D podklady) jsou převedené do `tools/audit/` jako malé samostatné Python 3 skripty (jen standardní knihovna; ověřeno Python 3.12): `_common.py` (git show/ls-tree čtení, lexer komentářů/řetězců), `static_audit.py`, `context_metrics.py`, `dependency_graph.py`, `private_overreach.py`, `queue_model.py` a `test_audit_tools.py`. Všechny mají `--rev <sha>` (výchozí `HEAD`) a čtou přes `git show`/`git ls-tree`, takže nic necheckoutují a nemění pracovní strom; `queue_model.py` přijímá `--rev` pro repo-relativní JSON (lokální soubory work/ bez revize) a umí `tests/run.ps1` `results.json` (`Suites`), `tools/measure-test-profiles.ps1` (`Runs` + `--run`) i testovací JSON (`profiles` + `--profile`). Porovnání manifestů zůstává jen `tools/test-manifest.ps1` (odkaz, bez duplikace). Návod je v `docs/dev/measurement-tools.md`, odkaz v `docs/dev/testing.md`; `AGENTS.md` zůstal beze změny (8 105 B).

**Reprodukce (dokumentováno vs. nástroj):**

| Oblast | Dokumentováno (VIII-A/B/D) | Reprodukováno | Rozdíl / vysvětlení |
|---|---|---|---|
| Statický audit 6057a3e | `scripts/` 174 souborů, ~77 000 řádků; `main.gd` 7 680 L / 340 f; `view_test.gd` `_telescope_checks` 634 L; řetězy 70 celkem, produkce 3 | `scripts/` 174 souborů, 77 080 řádků, 3 419 403 B, 4 011 f; `tests/` 69 souborů; `main.gd` 7 680 L / 328 801 B / 340 f; `_telescope_checks` 634 L; řetězy 70, produkce 3 (`playground.gd:173`, `sky_explorer.gd:368`, `:454`), testy 67 v 16 souborech | žádný; nástroj navíc vypisuje největší soubory/funkce (rozsah do dalšího `func` na stejné/menší odsazení) |
| Preload graf 6057a3e | 0 cyklů; 863 unikátních `preload`, 867 vč. `load`; self-load `animal_model.gd:119`; fan-out `main.gd` 80 | 863 / 867 hran, 927 literálů, 0 SCC > 1, self-loop `load` `scripts/view3d/animal_model.gd:119`, fan-out `main.gd` 80 | nástroj nově vypíše 6 literálů (2 cíle `tools/upload_probe.gd`, `experiments/view3d/perf_fixes.gd`) mimo `scripts/`+`tests/` jako `unresolved` a nepočítá je (původní skripty je tiše přeskakovaly); na 6057a3e čísla shodná |
| Privátní přesahy 6057a3e | `world._*` 1 136/48 v `scripts/`, 2 180/36 v `tests/`; generické `._*` 1 593 výskytů / 235 volání / 69 souborů | 1 136/48, 2 180/36; 1 593 / 235 / 69 | žádný; nový lexer zvládá i jednoduché a trojité řetězce, na 6057a3e dává stejná čísla |
| AI kontext před VIII-B (1e397f7d, staré výřezy) | vedoucí 31 723 B (7 734 + 524 + 23 465); pracovník 10 065 B (7 734 + 374 + 1 434 + 523) | 31 723 B; 10 065 B se stejnými částmi | žádný; výřezy se hledají podle struktury (body/sekce), ne pevných čísel řádků |
| AI kontext po VIII-B s dodatkem Muse (e5f4eb2b, nové výřezy) | vedoucí 22 847 B (7 910 + 594 + 14 343); pracovník ~11 034 B | 22 847 B; 11 034 B (7 910 + 321 + 1 055 + 427 + 1 206 + 115) | žádný; `--cut old` na e5f4eb2b dává 10 385 B (stejná metodika + 304 B pravidlo Muse v §3.7) |
| AI kontext na současném HEAD (f4557968) | 22 847 / 11 034 k VIII-B | 23 042 B (8 105 + 594 + 14 343) / 11 229 B | rozdíl +195 B je jen `AGENTS.md` (8 105 vs 7 910 B) po VIII-D commitu `68ae94f4` (řádek o `Astronomy`/`Performance`); `work/ai-workflow.md` i `CLAUDE.md` jsou shodné |
| Model fronty Full (A3 testing JSON) | @3 130,72 s původní / 124,76 s LPT; @4 116,22 s / 95,43 s; měřeno 130,8 s | @3 130,720 / 124,760 s (−4,56 %); @4 116,220 / 95,430 s (−17,89 %); měřená zeď 130,800 s | žádný; UI profil 82,400 s shodně |
| Model fronty fáze 3 (nová revize LPT, `new-lpt-full-j3-r1.json`) | naměřeno 397,5 s @3; @4 301,2 s | model @3 396,914 / 396,571 s; @4 (ze stejných délek) 300,500 / 300,715 s; na `new-lpt-full-j4-r1` @4 300,710 / 300,973 s (naměřeno 301,193 s) | model bez soupeření o CPU a režie startu; liší se od naměřené zdi o desetiny sekundy |

**Testy E3:** `python tools/audit/test_audit_tools.py` 11 testů OK (lexer bez komentářů/řetězců, privátní počty a řetězy, funkce/řádky, acyklický graf, dvouuzlový cyklus, self-load + komentář, unresolved cíl, ruční LPT příklad, formáty vstupů fronty, staré/nové výřezy kontextu, malý git fixture přes `--rev` bez checkoutu). Dále znovu prošly PowerShell testy nástrojů: `tools/test-benchmark-tools.ps1` 74/74, `tools/test-android-tools.ps1` 113/113, `tools/test-manifest-tool.ps1` 26/26, `tests/test-godot-import.ps1` 59/59, `tools/test-release.ps1` 88/88. `Full` se nespouštěl – `tests/run.ps1` ani herní soubory se neměnily. Historická data v `work/` se neupravovala.

### E4 – Ověření release draftu

`tools/verify-release-draft.ps1 -Version x.y.z` ověřuje GitHub release draft pouze read-only operacemi (`gh api` GET a `gh release download` do nového prázdného `%TEMP%\vlacky-release-verify-*`, po ověření složku smaže); nikdy nic nevytváří, neupravuje, nenahrává, nemaže ani nezveřejňuje a nemaže tagy. Čistá rozhodovací logika je v `tools/release-verify-common.ps1`, offline testy ve `tools/test-verify-release-draft.ps1` (zařazené v `release.yml` mezi testy nástrojů vedle `test-android-tools`, `test-benchmark-tools` a `test-release`). Kontroly: `github-api`, právě jeden release s tagem `vX.Y.Z` (`release-selection`), že jde o draft (`release-draft`; publikovaný release se bez `-AllowPublished` odmítne), přesný seznam 7 souborů včetně chybějících i neočekávaných (`expected-assets`), verze v tagu/názvu (`release-identity`), `download`, `checksums` proti `SHA256SUMS.txt` (6 artifactů), `latest-manifest` (verze, kód, package, URL, velikosti, SHA-256, source_commit, notes), `manifest-signature` (`latest.json.sig` base64 → 384 B → `openssl dgst -sha256 -verify updates/release_public.pem`), `apk-signature` (`apksigner verify --verbose --print-certs`, v2 true, jediný certifikát), `apk-certificate` (SHA-256 proti `$publishedCertificate` z `tools/release-ci.ps1` nebo `-ExpectedCertificateSha256`/`-CertificateFingerprintFile`; bez známého otisku `UNVERIFIED`, nikdy PASS), `apk-badging` (package/versionName/versionCode/not debuggable), `source-commit` (`source-commit.txt` = patička těla = `latest.json.source_commit`), `source-main` (zdrojový commit je předek/roven `origin/main` přes GitHub branch main + compare API), `release-target` (target_commitish a tag v release repozitáři), `project-files` (repository/package metadata; výchozí verze v repu jsou build-time přepisované, detail je vypíše), `release-notes` (tělo proti sekci CHANGELOG, limity 140/2000 znaků a patička) a `ci-results` (check-runs + workflow runs zdrojového commitu: žádné selhání/čekající joby, alespoň jeden úspěch; přeskočené podmíněné joby zvlášť). Každá kontrola je vypsána jako `PASS`/`FAIL`/`UNVERIFIED` s konkrétním důvodem; poslední řádek je `RESULT: PASS|FAIL|INCOMPLETE`, exit kód 0/1/2 a `UNVERIFIED` se nikdy nepočítá jako PASS. `-AllowPublished` je jen read-only diagnostika publikovaného vydání, výslovně označená „NOT a draft verification“; kontrola draftu zůstává FAIL. Dokumentace: `docs/dev/release-and-hygiene.md` (sekce „Automatické ověření draftu“); bod 5 „Skript na ověření draftu“ odstraněn z `PLAN.md` a následující body přečíslovány.

**Reálná data (read-only, 2026-12-16):** `gh release list` / API `repos/radimdvorak/vlacky-releases/releases` (76 vydání) neobsahují žádný draft. Proto byl nástroj spuštěn na nejnovější publikované `v0.41.0` v diagnostickém režimu `-AllowPublished`: 17 kontrol PASS (7 souborů, všech 6 SHA-256 proti `SHA256SUMS.txt`, `latest.json` včetně podpisu RSA-3072, `apksigner` v2 + certifikát `e67e8f7c…` shodný s `tools/release-ci.ps1`, APK badging 0.41.0/41000/not debuggable, `source-commit.txt` = patička = `latest.json` = `6057a3ea…` a předek `origin/main` `b9612c62…`, target `main` a tag `v0.41.0` v release repozitáři shodně `59e86875…`, poznámky 1233 znaků / shrnutí 100 znaků shodné s CHANGELOG, CI 10 úspěšných + 2 přeskočené bez selhání/čekání); jediná FAIL je `release-draft` (publikované vydání, diagnostika) → `RESULT: FAIL`, exit 1. Šlo o validaci parsování na reálných datech, **ne ověření draftu**; skutečný draft na GitHubu v této etapě neexistoval. Zjištění: release repozitář je oddělený od zdrojového, takže jeho tag `vX.Y.Z` ukazuje na commit release repozitáře (`target_commitish`), ne na zdrojový commit; zdrojový commit nástroj ověřuje v `source-commit.txt`, `latest.json`, patičce a na `origin/main`. Repo výchozí verze (`project.godot` 0.22.1, `updates/release.json` 0.22.1, `export_presets.cfg` 0.6.2) nejsou vydávaná verze – build skripty je přepisují ve staged kopii (`android.ps1:118-119,207-210`, `windows.ps1:46-55`), proto je nástroj nevyžaduje rovné vydávané verzi a verzi kontroluje v APK badging a `latest.json`.

**Testy E4:** `tools/test-verify-release-draft.ps1` 75 assertionů PASS (pure helpery i CLI fixtures se stubovaným `gh`/`apksigner`/`aapt`/`openssl`: platný draft, chybějící/neočekávaný soubor, špatná verze v názvu i `latest.json`, neshoda checksumu, špatný i chybějící otisk certifikátu, nedostupný `apksigner`, CI selhání/čekání/chybějící, příliš dlouhé i nekonzistentní poznámky, neshoda source commitu, tag/commit, commit mimo main, chyba podpisu manifestu, publikovaný release bez `-AllowPublished` i v diagnostice, gh neautentizovaný/offline, chybějící release; kontrola, že gh volá jen `api` a `release download`). Znovu prošly `tools/test-benchmark-tools.ps1` 74/74, `tools/test-android-tools.ps1` 113/113, `tools/test-manifest-tool.ps1` 26/26, `tests/test-godot-import.ps1` 59/59, `tools/test-release.ps1` 88/88, `python tools/audit/test_audit_tools.py` 11 testů. `Full` se nespouštěl – `tests/run.ps1` ani herní soubory se neměnily. Otevřené riziko: draft na živém GitHubu neexistoval, režim draftu je ověřen jen fixtures; CI check čte první stránku (`per_page=100`) check-runs/workflow runs; nástroj potřebuje přihlášený `gh` s read přístupem.