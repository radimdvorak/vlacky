# Maintenance VIII-A – statický audit a baseline

- **Výchozí revize:** `6057a3ea47e11f5bdda260c822911f5cfcfff55c` (ověřeno `git rev-parse HEAD`)
- **Větev:** `maintenance/viii-a-audit-baseline` (jediný pisatel, bez push)
- **Datum:** 2026-12-15
- **Rozsah:** jen statické čtení, `git log` a lehké skripty z `%TEMP%`. Godot, testy ani import **nebyly spuštěny** (měří je souběžné vlákno).
- **Strojová data:** [work/benchmarks/maintenance-viii-a-static-2026-12-15.json](benchmarks/maintenance-viii-a-static-2026-12-15.json)

## Shrnutí pro uživatele

Základy architektury se od Maintenance V nezhoršily: preload cykly dál nejsou žádné, privátní řetězy `world._a._b` v produkci jsou jen 2 a adaptivní `RenderOptions` drží. Nový dluh vznikl s Planetáriem: `SkyExplorer` a `SkyTelescope` sahají hluboko do privátních polí `ViewMode` a `Main`, takže obnova kamery visí na ručním seznamu polí. `main.gd` narostl od 0.31.0 o 18 % a `world_view.gd` o 64 %, zatímco `road_traffic.gd` je skoro stejný. Povinné AI instrukce narostly z 20 105 B na 31 723 B; historické zkušenosti z Sky II a IV zabírají asi 3,5 kB v každém úkolu. Dokument si protiřečí v tom, kdo je výchozí vedoucí, a OpenCode Go končí 17. 12. 2026. V nástrojích chybí ověření identity APK při `-ReuseInstalled` a `results.json` neobsahuje commit. Úlohy T1 a T2 jsou použitelné (u T2 po opravě zmražené fixture); jako T5 navrhuji malou opravu hlídané chyby vstupu.

## Metodika

- **Verze:** repozitář nemá git tagy (ověřeno lokálně i `ls-remote`). Místo nich release commity: 0.30.0 = `4bca66f8`, 0.31.0 = `57a4ff53`, 0.36.0 = `64907429`, 0.41.0 = `6057a3ea`.
- **Povinné instrukce:** `AGENTS.md` + `CLAUDE.md` + `work/ai-workflow.md` v bajtech na disku (původní definice [work/maintenance-ii.md](maintenance-ii.md) §2, [work/maintenance-v.md](maintenance-v.md):18-21). Rekonstrukce přesně vrací 34 561 B a 20 105 B; na 6057a3e je součet **31 723 B**. Bajty nejsou tokeny; spotřebu určuje prompt cache klienta ([work/maintenance-v.md](maintenance-v.md) §3).
- **Řádky / graf / priváty:** řádky = počet LF (+1 bez koncového LF). Graf závislostí z `preload`/`load` nad `scripts/` + `tests/` (`class_name` je v projektu 0×, ověřeno) s kontrolou cyklů přes SCC. Privátní přístupy počítá regex nad kódem bez komentářů a řetězců.
- **Churn:** `git log --name-only`. Historie má 689 commitů z 2026-12-02 až 2026-12-15, takže „90 dní“ je celá historie; měřím od 0.31.0 a od 0.36.0.
- Auditní skripty běží z `%TEMP%\vlacky-viii-audit*.py`, do repozitáře se necommitují.

## Baseline metriky (statické)

### Povinné instrukce a růst souborů

| Soubor | 0.30.0 | 0.31.0 | 0.36.0 | 0.41.0 |
|---|---:|---:|---:|---:|
| `AGENTS.md` | 13 406 B | 6 795 B | 6 795 B | 7 734 B |
| `CLAUDE.md` | 3 157 B | 524 B | 524 B | 524 B |
| `work/ai-workflow.md` | 17 998 B | 12 786 B | 18 111 B | 23 465 B |
| **Součet povinných** | **34 561 B** | **20 105 B** | **25 430 B** | **31 723 B** |
| `ARCHITECTURE.md` (podmíněně) | — | 10 361 B | 18 871 B | 23 146 B |

| Soubor | 0.31.0 | 0.41.0 | Změna |
|---|---:|---:|---:|
| `scripts/main.gd` | 6 506 L | 7 680 L / 328 801 B | +18 % |
| `scripts/view3d/world_view.gd` | 2 516 L | 4 130 L | +64 % |
| `scripts/view3d/view_mode.gd` | 1 106 L | 1 589 L | +44 % |
| `scripts/road_traffic.gd` | 2 487 L | 2 523 L | +1 % |
| `scripts/figure_walks.gd` | 625 L | 957 L | +53 % |
| `scripts/world_state.gd` | 556 L | 678 L | +22 % |

Planetárium vzniklo celé mezi 0.36.0 a 0.41.0: `scripts/view3d/sky_explorer.gd` (1 436 L), `scripts/view3d/sky_telescope.gd` (1 830 L), `scripts/view3d/constellation_layer.gd` (1 638 L). `scripts/` má 174 souborů a asi 77 000 řádků.

### Churn, závislosti, privátní přístupy

Od 0.31.0: 454 commitů, 2 252 doteků, 900 souborů. Nejvíc: `tests/view_test.gd` (68), `scripts/view3d/world_view.gd` (65), `tests/character_lod_checks.gd` (56), `PLAN.md` (54), `scripts/main.gd` (39). Od 0.36.0 vede `tests/view_test.gd` (59), `work/astronomical-sky.md` (44), `tests/astronomy_checks.gd` (38).

- **Preload graf:** 243 souborů, 867 hran, **0 cyklů**. Jediná samoodkazující hrana: `scripts/view3d/animal_model.gd:119` (`load` vlastního skriptu v `eye_positions`). Fan-out: `scripts/main.gd` 80 (75× `const … = preload`), fan-in nejvíc `scripts/main.gd` (41) a `tests/test_support.gd` (40).
- **`world._*`:** v `scripts/` 1 136 výskytů / 48 souborů (nejvíc `scripts/world_store.gd` 123, `scripts/road_traffic.gd` 118, `scripts/history_state.gd` 83, `scripts/figure_walks.gd` 79, `scripts/view3d/view_mode.gd` 59); v `tests/` dalších 2 180 / 36. Obecné `._*` v `scripts/`: 1 593 výskytů, 235 volání, 69 souborů.
- **Řetězy `world._a._b`:** 70 celkem, v produkci jen 2 (`scripts/view3d/sky_explorer.gd:368`, `:454`).
- **`static var` ve `scripts/view3d/`:** 11, všechny cache (např. `scripts/view3d/animal_rig.gd:54`, `scripts/view3d/forest_hlod.gd:14-15`). Žádný globální přepínač; přepínače drží `RenderOptions`.

### Kontext typické změny

Malé opravy před 0.41.0: `790799baf` (2 soubory, diff 3 982 B), `2762c7a0d` (4 soubory, 9 277 B), `262b8d9e0` (3 soubory, 11 544 B, z toho test +107 řádků). Typicky tedy 1 produkční soubor + 1 sada, ale agent otevírá celé velké soubory (`scripts/main.gd`, `scripts/view3d/world_view.gd`, `scripts/view3d/view_mode.gd`) a `ARCHITECTURE.md`. Integrační merge (14–75 souborů) jsou výjimky.

### Časy testů a importu

Doplní měřicí vlákno. Tento audit Godot nespouštěl, aby měření nezkreslil.

## A1 – Architektonické nálezy

| Oblast | Po Maintenance V | Na 0.41.0 | Verdikt |
|---|---|---|---|
| Preload cykly | 0 | 0 | Drží |
| Přesahy `world._a._b` v produkci | 6 | 2 | Lepší |
| `world._*` v `scripts/` | 1 054 / 47 (údaj v `ARCHITECTURE.md:18`) | 1 136 / 48 | Mírný nárůst; údaj v dokumentu je zastaralý |
| Globální přepínače 3D | 0 | 0 přepínačů, 11 `static var` cache | Drží pro přepínače |
| `scripts/entity_state.gd` | nový modul | 248 L, pole dne/denní fáze přes něj jdou | Drží, používán |
| ViewMode ↔ Explorer | neexistovalo | obousměrné privátní přístupy, ruční snapshot | Nový dluh (Etapa IV) |

**Odpovědnosti.** `scripts/main.gd` (7 680 L, 340 funkcí) je composition root a zároveň vstup, stavění, ukládání, historie, sezóny, audio a fasáda `request_*` (od `scripts/main.gd:7407`). Mapa v `ARCHITECTURE.md:52-67` už nesedí: tvrdí 6 754 řádků, `_ready` 438–632 (skutečně 525), `_process` 633–885 (937), `_draw` 6382–6459 (7310), fasádu 6460–6754 (od 7407). `scripts/view3d/world_view.gd` (4 130 L) nese materiály, přestavbu, sync, slunce/oblohu, pózy kabiny i materiály chůze; je to druhý composition root. `scripts/view3d/view_mode.gd` (1 589 L) vlastní přechody režimů, kameru, HUD, panel prostředí, frame guard i háčky pozorování. `scripts/road_traffic.gd` (2 523 L) od 0.31.0 narostl jen o 36 řádků. `scripts/astronomy/` je naopak čistý model statických funkcí bez `Node` — nejtestovatelnější část projektu.

**Přechody a kamera.** Jediný vlastník přechodu MAP/3D je `ViewMode.set_mode` (`scripts/view3d/view_mode.gd:365-428`): při přípravě se požadavek odloží do `_pending` (`scripts/view3d/view_mode.gd:371-374`), první vstup staví přes `_prepare` s `await` (`scripts/view3d/view_mode.gd:436-463`), návrat do mapy obnoví 2D kameru z `_view_before` (`scripts/view3d/view_mode.gd:416-419`). Pozorování není režim `ViewMode`: `SkyExplorer.enter` (`scripts/view3d/sky_explorer.gd:336-404`) uloží ručně 16 polí (mód, subjekt, focus, distance, yaw, look, cab úhly a rychlosti, lišta, nástroj, FOV, near, far, souhvězdí) a `exit` je píše přímo do `_vm.*` (`scripts/view3d/sky_explorer.gd:440-457`), včetně `_vm.mode` bez `changed.emit` (posílá ho `set_mode` na `scripts/view3d/view_mode.gd:428`). FOV se obnovuje vždy i při `exit(false)` (`scripts/view3d/sky_explorer.gd:437-438`). Každé nové pole kamery se tak musí přidat i do snapshotu, jinak se při návratu tiše ztratí. Dalekohled přidává třetí úroveň (západ planety → návrat do skutečného pohledu, `scripts/view3d/sky_telescope.gd:326`, `:356`; Zpět po úrovních `scripts/view3d/sky_explorer.gd:664`). Vstup v pozorování spotřebovává `SkyExplorer.handle_input` (`scripts/view3d/sky_explorer.gd:545`), `ViewMode` ustupuje přes `_explorer_on` (`scripts/view3d/view_mode.gd:698`). Zda `_explorer_ended` (`scripts/view3d/view_mode.gd:723`) vedlejší efekty přímé obnovy plně kompenzuje, jsem staticky nedočetl — viz otevřené otázky.

**Asynchronní načítání.** Vzory jsou opatrné: nejvýš jeden `load_threaded_request` (`scripts/view3d/constellation_layer.gd:381`), výsledek jen pro stále zobrazený záznam (`_poll_art_load`, `scripts/view3d/constellation_layer.gd:393-403`), při skrytí doběhne přes `_drain_art_load` (`scripts/view3d/constellation_layer.gd:452-458`); obdobně `scripts/sky_voice.gd:154` a `scripts/soundscape.gd:528-538`. Slabina: `_finish_art_load` (`scripts/view3d/constellation_layer.gd:408-416`) při nedokončeném vlákně blokuje přes `load_threaded_get` (snap, teardown) — omezeno na jednu texturu, ale v kritické cestě snímku.

**Duplicity.** (1) `_zebra_ok` pro mezery přes šev umí (`scripts/walkway_crossings.gd:257`, `:274`), vzorkování ne (`scripts/walkway_crossings.gd:251` pořád `clampf`); `_road_tangent` (`scripts/walkway_crossings.gd:1150-1159`) používá `fposmod`. To je úloha T1. (2) Shader + `standard` fallback pro každou oblohovou vrstvu (`scripts/view3d/astronomical_sky.gd`, `scripts/view3d/planet_layer.gd:463`, `scripts/view3d/constellation_layer.gd`) — záměrná cena za PowerVR, ale každá funkce se platí dvakrát. (3) 38 jednorázových capture sond v `tools/*.gd` s opakovaným nastavením scény; část je archivována, zbytek patří do úklidu. (4) HUD kabiny (`Control`, `scripts/view3d/view_mode.gd:577`) vs. kreslený overlay pozorování (`scripts/view3d/sky_explorer.gd:1258`) duplicita k mechanickému sloučení není.

**Vlastnictví a testovatelnost.** Data vlastní `WorldState`, pohledy čtou DTO a mění hru přes `Main.request_*` — hranice simulace/UI/vykreslování je v datech čistá. V ovládání ji ale `ViewMode`/`SkyExplorer`/`SkyTelescope` vzájemně obcházejí privátními přístupy (přes 100 výskytů `._*` mimo `world._*`). Čisté modely v `scripts/astronomy/` jdou měřit jednotkově; doprava, přechody režimů a dalekohled jen integrovaně přes celý `Main` — proto `tests/view_test.gd` patří mezi nejčastěji měněné soubory.

### Návrhy refaktoringů A1 (malé, samostatné)

| # | Změna | Dotčené soubory / kontrakty | Riziko | Přínos | Ověření |
|---|---|---|---|---|---|
| C1 | Snapshot/restore API kamery ve `ViewMode`; `SkyExplorer` přestane psát do `_vm.*`; obnova přes metodu s `changed` | `scripts/view3d/view_mode.gd`, `scripts/view3d/sky_explorer.gd` | Střední | Nová pole kamery se neztratí; konec tichých zápisů | sada `view` + test obnovy FOV/módu; ruční A/B na tabletu |
| C2 | Opravit mapu `scripts/main.gd` a čísla v `ARCHITECTURE.md` | jen dokumentace | Žádné | Navigace sedí | kontrola řádků `func` |
| C3 | Odstranit samoload `scripts/view3d/animal_model.gd:119` (oči ze statických dat) | `scripts/view3d/animal_model.gd` | Nízké | Pryč skrytá závislost i instance | `character_lod_checks` |
| C4 | Neblokující předání ilustrací místo `load_threaded_get` v kritické cestě, až po měření | `scripts/view3d/constellation_layer.gd:408-416` | Nízké–střední | Žádný blokující hook při přepnutí/teardownu | měření na zařízení + `astronomy_checks` |

Plošné dělení `scripts/main.gd`, `scripts/view3d/world_view.gd` ani `scripts/road_traffic.gd` nenavrhuji: jsou to composition rooty s drženými kontrakty; dělit jen při konkrétní změně v oblasti.

## A2 – AI Context & Workflow Audit

**Metodika bajtů je ověřená** (viz Metodika): na 6057a3e povinné instrukce = **31 723 B**, z toho `work/ai-workflow.md` 74 %. Růst od 0.31.0 (+11 618 B) je z 92 % růst `work/ai-workflow.md` (+10 679 B).

### Rozpor ve výchozím vedoucím (hlavní nález A2)

Tři vzájemně neslučitelné údaje:

- `AGENTS.md:33`, `work/ai-workflow.md:9`, tabulka v `work/ai-workflow.md:33` a §3.1 v `work/ai-workflow.md:69` říkají: výchozí vedoucí = **Gemini 4 Neon Medium**.
- `work/ai-workflow.md:70` (odrážka o benchmarku kolotoče) říká: **„Sol Medium je výchozí vedoucí“**.
- `work/ai-workflow.md:46` (§2 bod 2) říká: **„Sol Medium je výchozí i pro běžnou koordinaci“**.

Doporučení Sola je v [work/ai-leader-benchmark.md](ai-leader-benchmark.md):125; benchmark měl jediný běh na model a sám říká, že není statisticky průkazný ([work/ai-leader-benchmark.md](ai-leader-benchmark.md):19). Dokument nerozhodl, zda benchmark default přebíjí, nebo je jen zkušeností. Agent, který čte jen `AGENTS.md`, dostane jiný default než vedoucí čtoucí §3.1 celou. Primární reviewer Sol Medium je konzistentní všude (`AGENTS.md:33`, `work/ai-workflow.md:11`, `:47-54`). Rozhodnutí patří uživateli/vedoucímu před VIII-B (viz otevřené otázky).

### Duplicity a historická zátěž

Velikosti částí `work/ai-workflow.md`: §1 role s tabulkou asi 3 656 B, §2 asi 4 826 B, §3.1 asi 2 135 B, §3.3–§3.6 o předplatných a kvótách dohromady asi 3 171 B, §3.8 asi 3 996 B, §3.9 asi 1 280 B.

- Tabulka rolí (`work/ai-workflow.md:26-40`) kopíruje odrážky §1; má zůstat tabulka (nese sdílení kvót pro §3.4) a odrážky zkrátit.
- Dobré vzory jednoho zdroje už existují: výběr profilu testů (`AGENTS.md:45-52` → `docs/dev/testing.md`) a `-KeepInstalled`/P95 (`AGENTS.md:54-58` → `docs/dev/android-perf.md`) odkazují zpět a neduplikují. Vydání má tři vrstvy (`AGENTS.md:64-72`, `docs/dev/release-and-hygiene.md`, `work/release-actions.md`) — manuál je potřeba, shrnutí stačí kratší.
- **§3.8 Sky II** (`work/ai-workflow.md:138-150`, asi 2 330 B) a **Sky IV** (`work/ai-workflow.md:151-155`, asi 1 142 B) čte každý vedoucí před každým úkolem, i když řeší lampu. §3.3–§3.6 se mění s předplatnými a konzument je potřebuje jen při výběru modelu. Konkrétně OpenCode Go doběhne **17. 12. 2026** (`work/ai-workflow.md:87`) — dva dny po výchozí revizi; řádky DeepSeek v §1 a §3.2 se bez úpravy stanou mrtvými, ale stále načítanými instrukcemi. Pododstavec o PC rozlišení (`work/ai-workflow.md:59`) patří do `docs/dev/android-perf.md`. I `ARCHITECTURE.md` (23 146 B, povinná pro stavby/vozidla/ukládání) by pro změnu ukládání nepotřebovala sekci o animaci postav — tématické dělení ušetří víc než povinné instrukce.

### Delegování, dokončení, eskalace

Dokončení je jednoznačné a má zůstat doslovně: hotovo = commitnutý strom a doběhnuté testy v témže tahu (`work/ai-workflow.md:141`), vedoucí ověřuje `git status`/`git log`/`results.json` sám (`work/ai-workflow.md:142`). Eskalace má dvě hranice vedle sebe: Sky II „po třech neúspěšných pokusech“ (`work/ai-workflow.md:143`) vs. Sky IV „ani po dvou iteracích“ + u geometrie „eskaluj včas“ (`work/ai-workflow.md:153`). Sjednotit na jednu větu: dvě neúspěšné cílové iterace na týž nález = změna postupu nebo eskalace, u geometrie a transformací eskalace rovnou. U výjimky „vedoucí implementuje sám“ (`work/ai-workflow.md:44`) přepsat „o review rozhodne podle bodu 3“ na explicitní „u netriviální změny review zajistí“. Doplnit chybějící pravidlo: pracovník nesmí souběžným měřením rušit jiné měřicí vlákno.

Zkušenosti Sky II a IV, které musí zůstat normativní jako krátké věty v jádru: (1) měřitelná akceptační kritéria včetně tolerancí, jinak se práce cyklicky ladí; (2) dokončovací podmínka výše; (3) eskalační hranice výše; (4) u vizuálních úkolů průběžné rendery a limit pokusů; (5) po výkonnostních změnách hledat v review souběhy async načítání (zrušený výběr, odchod z režimu, přepnutí rendereru).

### Návrh cílové struktury (VIII-B, jen návrh)

Bez nového frameworku, tři vrstvy: **(1) Stabilní jádro povinné:** `AGENTS.md` a `CLAUDE.md` beze změny, `work/ai-workflow.md` zúžený na role (jedna tabulka), §2 pravidla včetně sjednocené eskalace, §3.1 po rozhodnutí o defaultu, §3.2, vzorec tempa jednou větou, §3.7, normativní věty Sky II/IV, §3.9 a §4. Odhad **15 000–17 000 B** místo 23 465 B; povinný součet pak asi **23 500–25 500 B** (−20 až −26 %). **(2) Historie na vyžádání:** nový `work/ai-workflow-history.md` převezme plné §3.8, odrážku o kolotoči a detailní stavy předplatných z §3.3–§3.6. **(3) Tematické příručky:** PC-rozlišení odstavec do `docs/dev/android-perf.md`, sekce animace postav z `ARCHITECTURE.md` do vlastního souboru pro postavičky/zvířata. Tvrdá bezpečnostní pravidla (delegování sdílené simulace, souhlas uživatele, worktree izolace, `-KeepInstalled`, zákaz `user://`, dokončovací podmínka) zůstávají doslovně v jádru; stěhuje se jen historie a stavy předplatných.

## A4 – Tooling & DX (statická část)

**1. `-ReuseInstalled` neověřuje APK.** `tools/experiment-3d-android.ps1:147` vyžaduje přesné předinstalované APK, ale `tools/experiment-3d-android.ps1:316` instalaci přeskočí bez kontroly (hashe na `:311` a `:341` kryjí fixturu a svět, ne APK). `tools/performance_android.ps1` problém nemá: instaluje vždy (`tools/performance_android.ps1:33`). Návrh pro VIII-D: `pm path` + `sha256sum base.apk` na zařízení proti `Get-FileHash` předaného APK; při neshodě znovuinstalovat přes `install -r` (nikdy odinstalace — zachová uložený svět a odpovídá Family Link ochraně i povinnému `-KeepInstalled` na `tools/experiment-3d-android.ps1:144`) a neshodu zapsat do výstupu. Fallback `versionCode` jen nouzově a s varováním. Cena asi 15 řádků; chrání každé opakované A/B měření před tichým měřením jiného APK.

**2. Revize ve výsledcích.** `tests/run.ps1:242-243` zapisuje do `results.json` jen `Profile/Jobs/Seconds/Checks/FailedSuites/Suites` — **bez commitu, dirty flagu, hashe diffu, verze Godotu a času**. Benchmark JSONy commit mají, ale pod různými klíči (`base_commit`, `source_commit`, `baseline_commit`) a dirty nikde. Návrh: razítko `commit` + `dirty` + při dirty `diff_sha256` do `tests/run.ps1` i benchmarků přes `tools/android-common.ps1` (asi 10 řádků na místo, jen nové klíče).

**3. Release draft.** Ruční kontrola v `work/release-actions.md:128-138` (7 souborů, base64 podpis, součty, `source-commit.txt`, certifikát a verze APK) jde skriptem kromě zkoušky na zařízení; [PLAN.md](PLAN.md):11 to už eviduje. Navrhuji `tools/verify-release-draft.ps1` (odhad 100–150 řádků, hodně z `tools/release.ps1`). Četnost nízká, přínos v nejchybovějším kroku (dekódování podpisu, `work/release-actions.md:133`).

**4. Výběr sad podle závislostí — nedoporučuji teď.** Profily jsou pevné mapy (`tests/run.ps1:18-33`). Odvození z preload grafu je technicky možné, ale skoro každá sada načítá přes `TestSupport` celý `Main` (`tests/test_support.gd`), takže graf je pro jádrové změny úplný a úspora malá; přesnost křehká (`*_checks.gd` volají sady nepřímo, [docs/dev/testing.md](testing.md):65). Stačí razítko z bodu 2; k automatickému výběru se vrátit, až `Full` viditelně poroste přes dnešních asi 14 sad.

**5. Souběh agentů.** Bezpečné: GUID temp složky testů i benchmarků (`tools/experiment-3d-android.ps1:165`), `.godot` cache per worktree, headless bez portů. Sdílené: jeden `adb` server a balík (dva agenti na zařízení se přepisují instalací), `user://` společné všem worktree (platí disciplína `persistence_enabled = false`), sdílené cache stažení v `%TEMP%` se za běhu nemažou. Pravidlo: testy souběžně po worktree ano, benchmarky na zařízení jeden agent na zařízení, měřicí a pracovní vlákno se nepřekrývají v CPU zátěži.

**6. Nový worktree.** Nemá `.godot/imported/`; doplní ji první `tests/run.ps1` (importní cesta s limitem, [docs/dev/testing.md](testing.md):16-21) nebo ruční `--import` podle `AGENTS.md:49`. Metadata jsou v repu, jde jen o lokální cache. Časy změří měřicí vlákno.

**7. Metriky agentů.** Dostupné z nativních záznamů (ověřeno v Maintenance V, [work/maintenance-v.md](maintenance-v.md) §3.1): Claude Code JSONL s deduplikací podle `message.id`, Codex sessions, OpenCode databáze, Antigravity transcripty. Relay MCP tokeny nevystavuje; `usage_limits` má celá procenta za sdílené účty. Moje tokeny v této relaci jsou **nedostupné**. Ve VIII-F navrhuji malý sběrač čtoucí jen vlacky worktree a dané datum, bez přihlašovacích údajů.

## A5 – Protokol baseline efektivity agentů (příprava)

Zdroj: [work/maintenance-benchmarks.md](maintenance-benchmarks.md) (zmrazeno 2026-12-07 nad `4bca66f`) a [work/maintenance-v.md](maintenance-v.md) §3. Zadání T1/T2 jsou doslovná, aby šla srovnat s historickými běhy. U T2 je fixture zastaralá — její oprava se musí zmrazit **před** prvními běhy VIII.

### T1 – Geometrická oprava v `walkway_crossings.gd` (S) — použitelné

Cíl existuje, chyba trvá: `scripts/walkway_crossings.gd:251` pořád `clampf(...)`, ačkoli funkce zná `closed` (`:249`) a pro mezery přes šev počítá (`:257`, `:274`).

> V `scripts/walkway_crossings.gd` oprav v `_zebra_ok` vzorkování `offset + side` tak, aby na uzavřeném silničním okruhu (`closed == true`) přecházelo přes šev pomocí `fposmod(offset + side, length)` místo `clampf` (stejně jako `_road_tangent`), s pojistkou pro `length < 1.0`. Do `tests/building_test.gd` přidej deterministický regresní test s uzavřeným silničním okruhem, kde lesní úsek leží těsně před švem a chodník protíná silnici těsně za švem: ověř, že zebra nevznikne, a že na stejném okruhu daleko od lesního úseku zebra vznikne. Ověř spuštěním `tests/run.ps1 -Suite building`.

Korekce z baseline: poloměr lesa je 26 jednotek, takže test potřebuje les končící asi na `length - 30` až `length - 32` ([work/maintenance-benchmarks.md](maintenance-benchmarks.md):69). **Akceptace:** vzorkování přes šev vč. pojistky; test selhává před a prochází po opravě (obě polarity); `building` sada 0 selhání, bez BOM.

### T2 – Ukládaný atribut lampy se Zpět/Znovu (M) — použitelné po opravě fixture

`manual_off` nikde není (ověřeno hledáním v `scripts/lamp.gd`, `scripts/world_store.gd`, `scripts/history_state.gd`, `scripts/entity_state.gd`), `WorldStore.VERSION` je 43 (`scripts/world_store.gd:35`) a schéma lampy používá `position` pole, ne `x`/`y`. Zadání pro VIII (sémantika původní, fixture aktualizovaná, před běhy zmrazit):

> Přidej k lampě (`scripts/lamp.gd`) volitelnou vlastnost `var manual_off := false`, která se ukládá a validuje v ukládání (volitelný boolean `"manual_off"`, výchozí `false`) a zachovává se při Zpět/Znovu (beze změny vizuálního chování, pokud `manual_off == false`). Do `tests/world_store_test.gd` přidej deterministický test, který: (1) načte starší JSON svět (současné schéma, `VERSION` 43) s lampou bez klíče `"manual_off"` a ověří `lamp.manual_off == false`, (2) přepne `lamp.manual_off = true`, zapíše krok historie, uloží a znovu načte svět a ověří `lamp.manual_off == true`, (3) provede Zpět (`false`) a Znovu (`true`). Ověř spuštěním `tests/run.ps1 -Profile Saving`.

**Akceptace:** starý JSON → `false` a projde validací; nevalidní typ odmítnut; uložení/načtení zachová `true`; Zpět `false`, Znovu `true`; `Saving` 0 selhání bez BOM. Místo implementace (původní cesta přes `world_store.gd`/`history_state.gd`, nebo společné pole v `scripts/entity_state.gd` podle `ARCHITECTURE.md:86`) sjednotit v zmrazeném textu před startem.

### T5 – Hlídaná chyba vstupu `_begin_feature` (S, UI/vstup) — nový návrh

Kandidát z [PLAN.md](PLAN.md):39. Ověřeno: `scripts/main.gd:5210` čte `Toolbar.FEATURE_ACTIONS[_tool]` bez hlídání, `Action.STATION` v mapě není (`scripts/toolbar.gd:73`), volající na `scripts/main.gd:1402-1403` hlídá, ale přímé API (`_select_tool(Action.STATION)` + `_begin_feature(pos)`) spadne.

> V `scripts/main.gd` ve funkci `_begin_feature` přidej hlídání: pokud `existing` je `null` a aktivní nástroj není klíčem v `Toolbar.FEATURE_ACTIONS`, funkce bez umístění a bez chyby skončí (no-op). Do vhodné existující sady přidej deterministický regresní test: vyber Stanici přes veřejné API, zavolej `_begin_feature(pos)`, ověř žádnou chybu, žádnou stavbu a nezměněný stav světa; ověř zároveň, že běžný nástroj (Lampa) přes totéž volání stavbu umístí.

**Akceptace:** přímé volání se Stanicí je no-op bez chyby; test selhává před opravou a prochází po ní; běžný nástroj dál umísťuje; dotčená sada 0 selhání. Úloha je malá, deterministická, bez zařízení i vizuálního úsudku. Alternativu pro Planetárium (fáze Venuše/Merkuru ve `standard` fallbacku, [PLAN.md](PLAN.md):29) zatím nezmrazuji: potřebuje průzkum standardního bakeru (`scripts/view3d/planet_layer.gd:463`). T3 a T4 pro VIII nepoužívám (T3 velká, T4 mezitím opravena, [work/maintenance-v.md](maintenance-v.md):85-87).

### Zmražený protokol měření (návrh pro VIII-F)

- **Revize:** `6057a3ea…` pro baseline „před“; po VIII-B/D/C stejné úlohy a metriky na nové revizi.
- **Model:** pracovník Muse Ember 1.1 Max (porovnatelné s Maintenance V); vedoucí stejný pro všechna kola; reviewer Sol Medium `readOnly: true`, číslován zvlášť.
- **Podmínky:** čistý worktree, stav `.godot` cache (čerstvý = studená) zaznamenán, žádné souběžné měření, střídavé pořadí.
- **Opakování/cache:** nejméně 3 běhy na úlohu a konfiguraci; `cache_create`/`cache_read` zvlášť, první běh po změně instrukcí označit; hlásí se medián a rozsah, bez statistických nároků při `n=3`.
- **Metriky na běh:** akceptace ano/ne; nálezy review P1/P2/P3 a opravná kola; tokeny (vstup bez cache, cache read/write, výstup, reasoning) zvlášť vedoucí/pracovník/reviewer; počty modelových požadavků, volání nástrojů a delegací; wall-clock práce, z toho čas testů, a organizační čekání zvlášť; delta `usage_limits` s poznámkou o sdíleném účtu. **Nedostupné = „nedostupné“, nikdy 0 ani odhad z bajtů.** Navíc odchylky od pravidel (chybějící `.uid`, BOM, změna mimo rozsah, necommitnutý strom).

## Prioritizace a návrh plánu VIII-B → VIII-D → VIII-E → VIII-C → VIII-F

Pořadí zachovávám: B je nejlevnější a snižuje kontext všem dalším etapám; D jsou malé bezpečné nástroje; E potřebuje razítka z D; C je nejrizikovější produkční změna; F nakonec měří celek a bez B/D by měřilo starý stav.

1. **VIII-B (priorita 1):** rozhodnout výchozího vedoucího; zúžit `work/ai-workflow.md` na jádro 15–17 kB; historii a stavy předplatných do `work/ai-workflow-history.md`; PC-rozlišení do `docs/dev/android-perf.md`; DeepSeek po 17. 12. 2026 odstranit/podmínit. Přínos: povinný kontext 31 723 B → asi 23 500–25 500 B a konec rozporu v defaultu. Riziko nízké, ověření: bajtový součet podle metodiky A2, klíčové věty v jádru, review Sol Medium, kontrolních 5 otázek na čerstvém agentovi. Sestava: vedoucí + Ember + Sol Medium.
2. **VIII-D (priorita 2):** D1 identita APK při `-ReuseInstalled` (§A4.1), D2 razítko commit/dirty/diff do výsledků, D3 `verify-release-draft.ps1`. Přínos: důvěryhodné výsledky. Riziko nízké (D1 fallback bez `sha256sum` jen s varováním). Ověření: D1 odmítne/reinstaluje při cizím APK; D2 klíče v `results.json`; D3 projde na skutečném draftu a selže po porušení součtu v kopii. Sestava: Ember + Sol Medium; D1 na zařízení až ve vyhrazeném okně.
3. **VIII-E (priorita 3):** pravidla souběhu a přípravy worktree do `docs/dev/testing.md` (`AGENTS.md` jen odkazuje). Automatický výběr sad podle závislostí vědomě nezavádět. Závislost na D2. Riziko nízké. Ověření: pravidla na jednom místě, žádná duplikace. Sestava: Ember, review vedoucím.
4. **VIII-C (priorita 4):** C2 mapa a čísla v `ARCHITECTURE.md`, C3 samoload `eye_positions`, C1 snapshot/restore API kamery (konec zápisů `SkyExplorer` do `_vm.*`), C4 jen po měření. Přínos: obnova kamery nezávislá na ručním seznamu polí. Riziko střední u C1. Ověření: sada `view` + `astronomy_checks`, nový test obnovy (nadhlad i kabina, mód/subjekt/FOV/nástroj), ruční kontrola na tabletu vč. Zpět po úrovních. Závisí na B a D. Sestava: vedoucí navrhuje API, Ember implementuje po podúlohách, Sol Medium reviewuje.
5. **VIII-F (priorita 5):** zmrazit T1/T2/T5 a protokol metrik, sběrač tokenů z nativních záznamů, nejméně 3 běhy na úlohu „před“ (6057a3e) a „po“ (po B/D/C), sekvenčně bez souběhu. Riziko: malý vzorek — hlásit medián a rozsah. Ověření: kompletní řádek metrik pro každý běh včetně „nedostupné“. Sestava: vedoucí koordinuje, Ember běží, Sol Medium hodnotí.

## Nezávislé review

(Prázdné — doplní se po review Sol Medium.)

## Otevřené otázky a neověřené oblasti

- **Kdo je výchozí vedoucí?** Neon (`AGENTS.md:33`, §1, §3.1) vs. Sol (`work/ai-workflow.md:46`, `:70`) — bez vědomého rozhodnutí nelze VIII-B dokončit. Audit doporučuje default zapsat stejně na obě místa; věcně: Neon pro rychlé úlohy, Sol jako reviewer a koordinace jen po potvrzení.
- Kompenzuje `_explorer_ended` (`scripts/view3d/view_mode.gd:723`) plně přímou obnovu v `SkyExplorer.exit`? Staticky nedočteno do konce; ověřit jako první krok C1.
- Proč `ARCHITECTURE.md:18` tvrdí 1 054 `world._*`, když audit měří 1 136? Sjednotit definici v C2.
- Tokeny pracovníka Muse jsou v této relaci nedostupné; kde Muse ukládá per-thread záznamy, jsem neověřoval. Sběrač VIII-F to musí zjistit, jinak zůstane „nedostupné“.
- Fáze Venuše/Merkuru ve `standard` fallbacku ([PLAN.md](PLAN.md):29) potřebuje před zadáním průzkum bakeru `scripts/view3d/planet_layer.gd:463`.
- Časy testů/importu a přípravy worktree doplní měřicí vlákno; tu jsou vědomě prázdné.
