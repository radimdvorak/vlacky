# Maintenance I – Audit architektury, udržitelnosti a efektivity AI

**Datum:** 2026-12-06  
**Výchozí revize:** `main` @ `4bca66f8c7980eb3352a5833294e97515e835dec` (`docs: prepare release 0.30.0`)  
**Větev auditu:** `maintenance/architecture-ai-efficiency-audit`  
**Rozsah:** pouze analýza a dokumentační návrh; produkční kód, herní chování, testy ani vydávací pipeline nebyly měněny.

---

## 1. Manažerské shrnutí

Projekt Vláčky je po vydání verze **0.30.0** funkčně bohatý, stabilní (všech 6 059 regresních kontrol v `Full` prochází) a má silná bezpečnostní pravidla i kvalitní 3D read-only datovou hranici (`WorldState` → `WorldView`). Rychlý růst (273 `.gd` souborů, 103,7 tis. řádků) ale vytvořil čtyři hlavní brzdy pro lidi i AI agenty:

1. **Vysoká daň za kontext AI a chybějící navigace v projektu:** povinné instrukce zabírají **13,1 KiB** v `AGENTS.md`, **17,6 KiB** v `work/ai-workflow.md` a **3,1 KiB** v `CLAUDE.md` (v Antigravity s Relay worktree se navíc `AGENTS.md` injektuje **dvakrát** — 26,8 KiB v každém tahu). Chybí `ARCHITECTURE.md` a aktuální mapa subsystémů, takže vedoucí, pracovník i reviewer opakovaně skenují 104 plochých souborů v `scripts/` a 6 466 řádků `scripts/main.gd`.
2. **Sériové úzké hrdlo testů a tření v čerstvém worktree:** `Full` vyrostl z 1 066 kontrol (10 s) na **6 059 kontrol (110,80 s)** (součet běhů sad 218,52 s), přičemž jediný monolitický `tests/advanced_play_test.gd` (10 910 řádků) běží **110,75 s** a nechává 2 ze 3 workerů stát. Navíc `tests/run.ps1` v čerstvém Relay worktree bez dokončeného importu visí všech 11 sad až do timeoutu (210 s), chybí srozumitelná diagnostika selhání a automatická kontrola UTF-8 BOM.
3. **Architektonické provázání kolem `Main`, riziko `tools/upload_probe.gd` a složitost `road_traffic.gd`:** 46 skriptů sahá **1 114×** do privátních `world._*` polí `Main`; v posledních 180 commitech bylo **11 z 12 změn** v `scripts/road_traffic.gd` opravou regresí křižovatek a rozestupů; serializace je ručně zdvojená mezi `world_store.gd` (JSON verze 40) a `history_state.gd`; existuje preloadový cyklus `world_state → (cargo →) boat → view3d/world_view → world_state` kvůli jediné konstantě `View.SCALE`; `tools/upload_probe.gd` na PC sahá do cest skutečné hry (konfigurace i fronta uploaderu).
4. **Výkon hry vyžaduje cílený, nikoli spekulativní přístup:** běžné 3D hraní (`regular`) na Galaxy Tab A7 plní limit P95 ≤ 40 ms i s vánočním módem (nejvýš 36,25 ms v jednorázovém měření z 5. 12. 2026). Prokázaná úzká hrdla jsou GPU fill rate (Moto G73 velký 3D svět 38–45 ms), cena mlhy na Adreno 610 (+8–9 ms avg), 2D dlouhé tahy silnic na A7 (106,8–128,3 ms) a přestavba 3D masek (synchronně až 4,97 s, asynchronní doplnění po zobrazení 1,24 s na Moto G73).

**Doporučená strategie:** Nezačínat riskantním přepisem `main.gd` ani `road_traffic.gd`. Nejvyšší poměr přínos/riziko má pořadí: **Maintenance II (bezpečné zštíhlení instrukcí s ověřením po klientech, ruční `ARCHITECTURE.md` + `work/INDEX.md`, izolace `tools/upload_probe.gd`, spolehlivý import a diagnostika v `tests/run.ps1` a rozdělení `advanced_play_test.gd` před rizikovými refaktoringy) → Maintenance III (rozpojení cyklu `boat → world_view`, úklid mrtvých 3D větví, zúžení `world._*` přímo u vlastníků dat, lokální odstranění O(n²) `cells.has()`, sladění sdílených polí serializace a až po testech extrakce z `road_traffic.gd`) → Maintenance IV (CI cache, úklid `tools/`/`experiments/`, opravy simulací a měřených úzkých hrdel výkonu) → Maintenance V (srovnání před/po na zmrazených úlohách T1–T4 a měření na zařízeních).**

---

## 2. Výchozí stav a inventura

### 2.1 Ověření vydání `0.30.0`, CI a repozitáře

- **Vydání `0.30.0` ověřeno:** v `radimdvorak/vlacky-releases` je zveřejněn release `v0.30.0` (`Vláčky 0.30.0`, `Latest`, publikováno `2026-12-06T22:30:13Z`).
- **CI stav na `4bca66f8c7980eb3352a5833294e97515e835dec`:**
  - Workflow `Vydání 0.30.0 (zveřejnit)` (run `47709532897`): **success** (9m 24s; všechny kroky včetně Windows, Android APK, podpisu a publikace).
  - Workflow `Testy` na `main` (run `47709505583`): **success** (3m 18s).
- **Stav větví a pracovních stromů (hygiena prostředí):**
  - Hlavní checkout `C:\Users\drad\git\vlacky` je čistý na `main` == `origin/main` (`4bca66f`).
  - V repozitáři je **80 lokálních větví** (z toho **29 již sloučených do `main`**, 6 se smazanou upstream větví `[gone]`) a **63 aktivních git worktrees** (převážně pod `%APPDATA%\Relay Experimental\worktrees\vlacky\`). Žádné existující větve ani worktrees nebyly tímto auditem dotčeny.

### 2.2 Inventura kódu a dokumentace (`4bca66f`)

| Kategorie | Souborů | Velikost | Řádků | Poznámka |
|---|---:|---:|---:|---|
| Produkční GDScript (`scripts/`) | 138 | 2 170,7 KiB | 50 825 | `scripts/` kořen 104 (37 485 L), `view3d/` 29 (12 454 L), `updates/` 3, `diagnostics/` 1, `ui/` 1 |
| Testy (`tests/`) | 53 | 2 091,6 KiB | 39 661 | 11 regresních sad + 2 průzkumné + pomocné `*_checks.gd` a `simulation/` |
| Experimenty (`experiments/`) | 42 | 376,6 KiB | 7 914 | `view3d/` (většina), `lamps/`, `chimney_smoke/` |
| Nástroje GDScript (`tools/*.gd`) | 39 | 218,9 KiB | 5 226 | 14 aktivních, **21 jen z `work/`**, **4 zcela bez odkazu** |
| Addons (`addons/*.gd`) | 1 | 0,6 KiB | 27 | Sentry wrapper |
| **Celkem `.gd` v repozitáři** | **273** | **4 858,3 KiB** | **103 653** | + 3 scény `.tscn` |
| Nástrojové skripty (`tools/*.ps1,.sh,.py`) | 34 | 230,8 KiB | 3 616 | Build, release, Android/Windows, testy, audio generátor |
| CI workflows (`.github/workflows/`) | 4 | 51,2 KiB | 1 111 | `tests.yml`, `build.yml`, `nightly.yml`, `release.yml` |
| Pracovní studie (`work/*.md,.html,.json`) | 114 | 2 602,4 KiB | — | Benchmarky, návrhy, studie (obsahuje `.gdignore`) |

#### Největší produkční soubory (kandidáti z zadání)

| Soubor | Velikost | Řádků | Out-deg (`preload`/`load`) | Verdikt auditu |
|---|---:|---:|---:|---|
| `scripts/main.gd` | 262,6 KiB | 6 466 | 74 | God-object a service locator; zúžit přístupové hranice a postupně extrahovat jasně oddělitelné fasády, ne big-bang přepis |
| `scripts/road_traffic.gd` | 116,3 KiB | 2 442 | 4 | Nejvyšší regresní riziko (11/12 fix commitů); nejdřív testy, pak oddělit čistou geometrii a rozestupy |
| `scripts/view3d/world_view.gd` | 109,6 KiB | 2 493 | 24 | Čisté čtení z `WorldState`, ale míchá stavbu, živou synchronizaci, prostředí a bubliny; střednědobě oddělit `surface_builder`/`environment` |
| `scripts/view3d/scenery.gd` | 102,2 KiB | 2 075 | 13 | Obsahuje terén, vegetaci, vodu, budovy i živý stav + 11+ produkčních statik mutovaných experimenty |
| `scripts/toolbar.gd` | 76,8 KiB | 1 532 | 19 | ~104 hodnot `Action`, 4 paralelní tabulky, inline `ToolButton` (256 L); sdílet katalog staveb/ikon |
| `scripts/boat.gd` | 72,8 KiB | 2 062 | 6 | Kohezní simulace; **okamžitě rozpojit cyklus** (`View.SCALE` a `BoatModels` pro 2D wake), jinak nedělit předčasně |
| `scripts/roads.gd` | 70,6 KiB | 1 559 | 13 | Míchá síť, plánování, mosty a 2D kresbu; střednědobě oddělit kresbu a bridge cache |
| `scripts/view3d/infrastructure.gd` | 63,5 KiB | 1 416 | 5 | Míchá výškové profily tratí/silnic s 3D geometrií mostů/tunelů/závor |
| `scripts/walkway_crossings.gd` | 56,3 KiB | 1 222 | 5 | Deterministické, ale 67× sahá do `world._*` (včetně `_roads._rail_buckets`) a má vlastní kopii DDA |
| `scripts/world_store.gd` | 54,3 KiB | 1 121 | 27 | Robustní atomický save (VERSION 40); hlavní bolest je ruční duplikace s `history_state.gd` |

---

## 3. Mapa současné architektury

### 3.1 Přehled subsystémů a odpovědností

| Subsystém | Hlavní vstupní body | Vlastnictví dat / hranice | Zdraví |
|---|---|---|---|
| **Stav světa a koordinace** | `scripts/main.gd` (6 466 L), `scripts/world_state.gd` (544 L) | `WorldState` vlastní kolekce a prostředí; 4 uzly (`roads`, `streams`, `walkways`, `landscape`) mají výchozí `WorldState.new()` přepisovaný v `main.gd:433-448`. 46 skriptů ale obchází `WorldState` přes 1 114 přístupů `world._*`. | **Smíšené** (read API pro 3D výborné; vnitřní hranice rozbité) |
| **Vstup, stavění, náhledy, pomůcky** | `scripts/main.gd:840-3147, 4034-6095`, `scripts/building_aids.gd` (702 L), `scripts/road_sidewalks.gd` (750 L) | Rozpracovaná gesta a náhledy žijí přímo v `Main` (přes 40 stavových polí). `building_aids.gd` a `road_sidewalks.gd` jsou kohezní, ale sahají přes `world._*`. | **Přetížené v `Main`** |
| **Geometrie: silnice, koleje, chodníky, mosty, přejezdy** | `scripts/roads.gd`, `road_network.gd`, `road_geometry.gd`, `track*.gd`, `rail_*.gd`, `walkways.gd`, `walkway_crossings.gd`, `bridge_profile.gd`, `stream_network.gd` | Koleje už dobře delegují na `track_connections`, `track_erasing`, `track_repair`, `rail_junction`, `rail_network`. Silnice a chodníky mají kvalitní jádro, ale 5 kopií mřížkového průchodu (DDA/supercover) a ruční pořadí invalidací. | **Dobré jádro, duplicitní utility** |
| **Simulace (vlaky, auta, lodě, postavičky)** | `scripts/train.gd`, `scripts/road_traffic.gd`, `scripts/road_car.gd`, `scripts/boat.gd`, `scripts/cargo.gd`, `scripts/figure_walks.gd`, `scripts/produce_takers.gd` | Vlaky a lodě jsou relativně kohezní; `road_traffic.gd` a `figure_walks.gd` přímo čtou UI/editační příznaky z `Main` a `Toolbar`. | **`road_traffic` rizikové**, zbytek slušný |
| **Navigace, rezervace, kolize, prostorové indexy** | `scripts/road_traffic.gd`, `scripts/road_network.gd`, `scripts/walkways.gd`, `scripts/lake_navigation.gd`, `scripts/stream_network.gd`, `scripts/road_sidewalks.gd` | Každý subsystém si drží vlastní prostorový index (`BUCKET` 64 / `CELL` 128 / `SegmentIndex` 64). V `road_traffic.gd:91-179` je ~30 vzájemně provázaných cache. | **Roztříštěné** |
| **Ukládání, migrace a Zpět/Znovu** | `scripts/world_store.gd` (VERSION 40), `scripts/world_save_job.gd`, `scripts/history_state.gd` | Atomické ukládání se zálohou a validací je velmi spolehlivé; `history_state.gd` drží identitu uzlů. Obě vrstvy ale ručně serializují tytéž entity dvakrát. | **Spolehlivé, vysoká změnová režie** |
| **2D a 3D vykreslování, LOD, roční období** | 2D: `landscape.gd`, `*_art.gd`, `batch_canvas.gd`; 3D: `scripts/view3d/` (`world_view.gd`, `scenery.gd`, `infrastructure.gd`, `view_mode.gd`, `model_lod.gd`, `forest_hlod.gd`, `ground_shadows.gd`) | 3D pohled čte svět čistě přes `WorldState` DTO a správně odděluje podpis přestavby od živého stavu. Znečištěno experimentálními statikami, `render_profile` přepínači a HLOD v1. | **Architektonicky čistý základ, nános experimentů** |
| **Uživatelské rozhraní** | `scripts/toolbar.gd`, `scripts/ui/icons.gd`, `scripts/vehicle_controls.gd`, `scripts/selection_hint.gd`, `scripts/cab_picker.gd` | Přidání nové stavby zasahuje 7–10 souborů (stringové druhy staveb v ~11 souborech, stringové klíče ikon v ~40 místech, 4 paralelní tabulky v `toolbar.gd`). | **Vysoká změnová režie** |
| **Diagnostika, aktualizace, platformy** | `scripts/updates/*`, `scripts/diagnostics/crash_reports.gd`, `server/upload-worker/src/index.ts` | Bezpečné ověřování podpisů, SHA-256 i souhlasu rodičů. GPU detekce (`BXM8256`, `ADRENO610`) je duplikována ve 3 souborech; `upload-worker` má 4 high vulnerabilities v `devDependencies`. | **Bezpečné, drobný úklid** |

### 3.2 Mapa `scripts/main.gd` (6 466 řádků, 296 funkcí)

| Řádky | Odpovědnost | Poznámka |
|---|---|---|
| 1–418 | Stav, konstanty, 15 kompatibilních getterů do `world_state` | Nutné zachovat, dokud moduly čtou `world._*` |
| 419–603 | `_ready()` — composition root (~30 uzlů, injection `model`, signály) | Patří do `Main`; lze jen rozčlenit na pomocné `_wire_*()` |
| 604–839 | Persistence, autosave, `_process` koordinace | Funkční; sdílet jen `is_editing()` |
| 840–1946 | Vstup a gesta (`_begin/_move/_end_interaction` = 651 L) | Největší koncentrace stavu nástrojů; nedělit naráz |
| 1947–3147 | Stavění silnic, aut, vody, mol, lodí, chodníků | Sekční komentář na `:1947` je zastaralý („Přetáčení nákladu“) |
| 3148–3700 | Náklad, přání, nakládání | Soudržná oblast (kandidát na pozdější `WishDirector`) |
| 3700–4033 | Prostředí, počasí, sezóna, audio, vzhled | Oddělitelné jako `EnvironmentController` |
| 4034–4672 | Stavby, mosty, tunely, vagony, postavy, historie | Vysoká provázanost s náhledy; nechat orchestraci v `Main` |
| 4673–5106 | Stanice, kamera, kino, bounds, reset | `CameraController` oddělitelný bez rizika |
| 5107–6095 | Kreslení a editace tratí | Již deleguje na `track_*.gd` / `rail_*.gd` — nechat |
| 6096–6174 | `_draw()` — už jen overlay (mřížka, snap kroužky) | Dobře vyčištěné (pozadí je v `landscape.gd`) |
| 6175–6466 | Veřejná fasáda příkazů pro 3D a hraní (`request_*`) | Čistá hranice; snadno přesunutelná do fasády |

### 3.3 Ověření starší dokumentace (`work/world-state.md`)

`work/world-state.md` je **výrazně zastaralý** a musí být aktualizován (nebo nahrazen kapitolou v `ARCHITECTURE.md`):
- `work/world-state.md:3` uvádí formát JSON **verze 22**, zatímco `scripts/world_store.gd:31` je na **`VERSION := 40`** (18 nezdokumentovaných migrací).
- Tabulka API opomíjí přidané čtecí metody: `read_boats` (`world_state.gd:347`), `scan_live_features` (`:424`), `read_depots` (`:454`), `read_chimneys` (`:463`), `read_locomotives` (`:472`), `read_playgrounds` (`:489`), `read_gardens` (`:499`).
- Tvrzení „No renderer or JSON IO“ (`world_state.gd:1-2`) dnes porušuje přímý i tranzitivní preload `world_state.gd:8 → boat.gd:10 → view3d/world_view.gd` (a `world_state.gd:7 → cargo.gd:12 → boat.gd:10`).
- Tvrzení „nevzniká jiný model“ není vynuceno v kódu: `roads.gd:35`, `streams.gd:27`, `walkways.gd:37`, `landscape.gd:16` vytvářejí defaultní `WorldState.new()`, které `main.gd:433-448` přepisuje za běhu.

### 3.4 Co záměrně NECHAT beze změny

Následující části architektury jsou zdravé, osvědčené a jejich přepis by přinesl víc rizika než užitku:
1. **`WorldState` read API a `RefCounted` DTO** (`world_state.gd:69-205`) + čisté čtení v `view3d/world_view.gd` (0 přímých přístupů `world._*`).
2. **Oddělení podpisu 3D přestavby od živého stavu** (`world_view.gd:1621-1672`, předčasný návrat `_sync_environment` na `:1789`).
3. **Atomické ukládání a obnova** (`world_store.gd` + `world_save_job.gd` — záloha `.bak`, `_future_version`, validace) a **identitní undo** (`history_state.gd`).
4. **Čisté geometrické a grafové moduly:** `road_network.gd`, `road_geometry.gd`, `stream_network.gd` a extrahované kolejové moduly (`track_connections.gd`, `track_erasing.gd`, `track_repair.gd`, `rail_junction.gd`, `rail_network.gd`).
5. **Měřené jádro 3D LOD a dávkování** (`model_lod.gd:475-700`) a **vánoční jediný zdroj pravdy** (`world_state.gd:65` `christmas_active()`).
6. **Bezpečnostní ověřování aktualizací a souhlasů** (`scripts/updates/*`, `scripts/diagnostics/crash_reports.gd`, validace obálky v `server/upload-worker/src/index.ts:44-83`).
7. **Sondy `Probe` v produkci** (`cpu_probe.gd:18-19` má levný early-return; nemazat).

---

## 4. Prioritizované architektonické nálezy

| ID | Priorita | Oblast / důkaz (`soubor:řádek`) | Problém a příčina | Dopad | Navrhované řešení (a alternativa) | Pracnost | Přínos / jistota | Riziko / závislosti | Ověření |
|---|---|---|---|---|---|---|---|---|---|
| **A1** | **P1** | Preload cyklus: `world_state.gd:8 → boat.gd:10 → view3d/world_view.gd:46 → world_state.gd` (i přes `cargo.gd:12`; `boat.gd:9,33,1811,1838`) | Simulační entita `boat.gd` preloaduje celý 2 493řádkový `world_view.gd` **jen kvůli konstantě `View.SCALE` (`0.02`)** a `boat_models.gd` kvůli 2D brázdě (wake). | Data model táhne 3D renderer; 3 kruhové závislosti v grafu skriptů. | Přesunout `SCALE` do drobného neutrálního modulu (např. `world_scale.gd` nebo `boat_art.gd`) a sdílenou 2D wake geometrii vyjmout z `BoatModels`. | **S** | Vysoký (čistota vrstev) / **Potvrzeno** | Nízké | `tests/run.ps1 -Profile Full` + 2D/3D render loďky |
| **A2** | **P1** | `main.gd` jako netypovaný service locator: **1 114 přístupů `world._*`** ve 46 souborech (`world_store.gd` 140, `road_traffic.gd` 120, `history_state.gd` 105, `figure_walks.gd` 88, `walkway_crossings.gd` 67, `building_aids.gd` 64, `roads.gd` 59, `view_mode.gd` 36); `var world` bez typu ve 26 souborech. | `WorldState` nabízí jen data/DTO, chybí úzké veřejné dotazy a sdílený predikát editace (`main.gd:693` vs. `figure_walks.gd:77`, oba kontrolují 10 UI flagů). `walkway_crossings.gd:278-279,327` čte privátní `_roads._rail_buckets`. | Silná provázanost; simulační moduly znají UI stav a nelze je snadno izolovaně testovat; vysoký kontext nutný pro AI. | Fázovaně po konkrétních volajících (ne zavádět obecnou druhou vrstvu typu `WorldServices`, která by jen duplikovala přístup): (1) pilot `Main.is_editing()` (S); (2) úzké veřejné dotazy přímo u vlastníků dat (`WorldState`/`Main`, např. `road_network()`, `stations()`, `features_of_kind()`, `season()`) a typování `world` v 3D/UI (M); (3) odstranit čtení UI příznaků ze simulace a privátních cache `_roads._rail_buckets` (M). | **S → M** | Vysoký / **Potvrzeno** | Nízké–střední | Cílené sady (`UI`, `Play`, `view`) + `Full` |
| **A3** | **P1** | Mrtvý experimentální kód v produkci 3D: HLOD v1 (`forest_hlod.gd:21-146`, `model_lod.gd:22-25,323,345,373`), `character_levels` write-only (`model_lod.gd:98,623,631`), prázdný `ANDROID_GPU_MSAA` (`view_mode.gd:49`), `surface_details.gd:14-15` (`supported()` vždy `true`), `set_sky` (`world_view.gd:1784`), nehybridní větev `lamp_lighting.gd:48,66,128`, obrácená vazba `tests/painted_view_checks.gd:86` → `experiments/view3d/landscape_cost.gd`. | Experimentální A/B přepínače zůstaly v produkčních třídách i po uzavření studií v `work/`. | Šum při čtení 3D kódu pro lidi i AI, riziko aktivace zamítnuté cesty, zbytečná složitost cache klíčů. | Odstranit prokazatelně mrtvé větve (HLOD v1 po ověření referencí v `comparison.gd`, `character_levels`), přesunout testovací helper z `experiments/` do `tests/`. | **S** | Střední–vysoký / **Potvrzeno** | Nízké | `tests/run.ps1 -Suite view` + `Full` |
| **A4** | **P2** | Průchod mřížkou (DDA/supercover) a kvadratické `cells.has()`: `walkways.gd:542`, `walkway_crossings.gd:105`, `railside_blockers.gd:120`, `view3d/scenery.gd:275` (každý s mírně jiným kontraktem rohů; oproti tomu `road_sidewalks.gd:693` `SegmentIndex` indexuje středy krátkých úseků a už deduplikuje slovníkem). | Lineární `cells.has()` v `walkways.gd` / `walkway_crossings.gd` vede k O(n²) u patologicky dlouhého uloženého tahu (~0,5 s na PC, `PLAN.md:108`); více kopií supercoveru s odlišnou sémantikou rohů (boční buňky u chodníků vs. diagonální krok v `railside_blockers.gd:153` / `scenery.gd:308`). | Pomalý index patologického tahu a riziko jemného rozchodu okrajů při neuváženém sloučení. | **Neslučovat různé geometrické kontrakty naslepo:** (1) nejprve lokálně nahradit `cells.has()` slovníkem při zachování pořadí výsledku v `walkways.gd` a `walkway_crossings.gd` a změřit dlouhý uložený tah (S); (2) sdílet do společné utility jen varianty s prokázanou shodou na rozích, koncích a při dosažení limitu (S–M). | **S (oprava O(n²)) / S–M** | Střední–vysoký / **Potvrzeno** | Střední (citlivost rohů buněk) | `building`, `Play`, `Simulation` + mikrobenchmark dlouhého chodníku |
| **A5** | **P2** | `scripts/road_traffic.gd` (2 442 L, ~30 mutable cache na `:91-179`): **11 z 12 posledních commitů** od `0.27.0` byly opravy regresí (křižovatky, ostré rohy, STOP, terminály, odpojená auta). | V jednom souboru jsou namíchané 4 oblasti (geometrie ramen/trimů, rozestupy/kapsule, arbitráž křižovatek, přechody/terminály) s vrstvením heuristik a 6–8 booleovskými parametry (`clear_pose:843`, `_clear_cars:887`). | Nejvyšší koncentrace regresí v projektu; každá úprava vyžaduje načtení celých 116 KiB a má nepředvídatelné vedlejší účinky. | **Ne big-bang!** (1) Nejdřív zmapovat existující regresní pokrytí pro 11 opravených situací a doplnit jen chybějící testy (M); (2) extrahovat čistou bezstavovou geometrii (`junction_geometry.gd`) a výpočet odstupů (`vehicle_spacing.gd`) (M); (3) stavovou arbitráž (`JunctionArbiter`) dělat jen při doloženém pokračujícím regresním problému (L, podmíněno). | **M (krok 1–2) / L–XL (plně)** | Vysoký / příčina **Potvrzena**, přínos plného `JunctionArbiter` **Hypotéza** | **Vysoké** (emergentní chování dopravy) | `Full` + `Story` + `simulate_play.ps1 -Profile RoadsStress,Village` |
| **A6** | **P2** | Zdvojená ruční serializace: `world_store.gd` (JSON capture/restore/validate/migrate, 1 121 L) vs. `history_state.gd` (undo snapshot/apply, 250 L). | Každý nový atribut entity se dnes ručně zapisuje na 5–7 místech (save, load, validate, migrate, undo capture, undo apply). JSON řeší validaci, verze a indexy vazeb, kdežto historie drží uzlovou identitu a živý stav. | Vysoká „change amplification“ a riziko rozchodu Zpět/Znovu s uložením (opomenuté pole po reloadu). | Nejdřív přidat paritní regresní test přes starý save, reload a undo/redo pro konkrétní pole (S); poté sdílet jen popis polí se stejnou sémantikou (ne nutit jednotný codec přes rozdílnou sémantiku uzlových identit a migrací). | **S (paritní test) / M (sdílená pole)** | Vysoký / **Potvrzeno** | Střední (kompatibilita uložených světů!) | `Saving` (`world_store`), `Full`, `Story` (save/reload za chůze) |
| **A7** | **P2** | Rozptýlené stringové typy staveb, ikon a sezónní/GPU tabulky: `"bus_stop"` ~20×, ruční seznam `["parking","fuel","depot","bus_stop","bus_terminal"]` v 11 souborech (přestože `road_sidewalks.gd:67` už definuje `BUILDING_KINDS`); `icons.gd:65` klíče jako nekontrolované stringy (~40 míst); GPU tabulky (`BXM8256`, `ADRENO610`) ve 3 souborech (`surface_details.gd`, `shadow_compatibility.gd`, `view_mode.gd`); duplicitní `FOLIAGE` a počasí `["rain","snow","fog"]`. | Postupné přidávání objektů bez sdíleného katalogu. | Přidání jediné nové stavby vyžaduje úpravu 7–10 souborů; překlep v názvu ikony či druhu stavby selže až za běhu. | (1) Sdílené konstanty druhů staveb a ikon (`FeatureKinds`, konstanty v `icons.gd`, S); (2) jeden `device_profile.gd` pro normalizaci GPU a profily zařízení (S); (3) sjednocení shodných palet a `Weather.is_cloudy()` (S). | **S–M** | Střední–vysoký / **Potvrzeno** | Nízké | `UI`, `view`, `Full` |
| **A8** | **P2** | Experimentální přepínače a statiky v produkci 3D: `view_mode.gd:189` (`model_lod_enabled = render_profile.is_empty()`), `experiment.gd:6` a `tablet_entry.gd:450` používají `"tablet"` (vypíná LOD i malované stíny!); 11+ produkčních `static var` v `scenery.gd:28-63`, `model_lod.gd:20-25`, `world_view.gd:40` mutovaných z `comparison.gd` a testů. | Rychlé A/B experimenty se zapisovaly přímo do statických proměnných produkčních tříd. | Riziko, že ruční „Prohlížet 3D – tablet“ měří jinou vykreslovací cestu než skutečná hra; skrytý globální stav mezi testy. | Nahradit `render_profile` řetězce malým typovaným konfiguračním objektem (`RenderOptions`), odstranit zamítnuté A/B varianty a omezit statickou mutaci. | **M** | Střední / **Potvrzeno** | Střední (benchmark skripty a cache klíče `scenery.gd:932,985`) | `view` + ověření benchmark profilů `gameplay` vs `tablet` |
| **A9** | **P2** | Ruční pořadí invalidace cache a nejednoznačné pojmenování `crossings`: `main.gd:2207-2212`, `3126-3139`, `roads.gd:249-263`; tři různé objekty nazvané `crossings` (`world_state.gd:27`, `roads.gd:62`, `walkways.gd:58`); implicitní `WorldState.new()` v `roads/streams/walkways/landscape`. | Organický růst subsystémů bez jasně pojmenovaných hranic. | Chybějící krok v pořadí způsobí staré kolize/kresbu; nováček či AI snadno invaliduje špatný `crossings`. | Přejmenovat 3 druhy `crossings`, přidat `assert(model == world_state)` v `_ready()` a zavést společné editační pomocníky **jen pro editace se shodnými účinky** (ne globální `after_edit(kind)`, který by zakryl oprávněné rozdíly v pořadí invalidací). | **S–M** | Střední / **Potvrzeno** | Střední | `Full` + `Simulation` |
| **A10** | **P3** | Velké soubory s více rolemi: `world_view.gd` (2 493 L), `scenery.gd` (2 075 L), `infrastructure.gd` (1 416 L), `toolbar.gd` (1 532 L), `roads.gd` (1 559 L), `main.gd` input handlery (1 106 L). | Dlouhodobý růst funkcionality v existujících souborech. | Zhoršená orientace a vyšší spotřeba tokenů při načítání celého souboru; u `main.gd` a `toolbar.gd` časté konflikty a churn. | Dělit **až po** doložení konkrétního přínosu a po úpravě testů, po čistých švech (s ověřením cache, živé synchronizace a renderů): `infrastructure.gd` → `height_profile.gd`; `world_view.gd` → `surface_builder.gd` / `environment`; `toolbar.gd` → oddělit `ToolButton`; u `main.gd` nejdřív sekční komentáře a malé izolované kontrolery, nikoli velký přepis vstupu. | **M–L** | Střední / **Potvrzeno** | Střední (vysoké u `main.gd` vstupu) | `view`, `UI`, `Full` + 2D/3D rendery |
| **A11** | **P3** | Legacy `multiple_stations_enabled` (`main.gd:247,3715,4682`, `_station`, 31 volání `_all_stations()`). | Původní podpora jedné stanice; v produkci vždy `true`, ale **6 testovacích souborů nastavuje `= false` přímo** a **7. je sdílený `TestSupport.fresh_world` (`tests/test_support.gd:30`), kde je `false` výchozí hodnota** (týká se tedy i nepřímých volajících; naproti tomu `tools/building_aids_benchmark.gd:102` a `world_store_test.gd:1072` nastavují `= true`). | Zbytečná kompatibilní větev a matoucí dualita `_station` vs. `_stations`. | Neodstraňovat naslepo; až při úklidu testů převést přímé i nepřímé volající `TestSupport.fresh_world` na výchozí vícestaniční režim a pak větev smazat. | **M** | Nízký–střední / **Potvrzeno** | Nízké–střední | `Full` |
| **A12** | **P1** | Izolace `tools/upload_probe.gd` (`tools/upload_probe.gd:13`, `scripts/world_uploader.gd:88,217,242`, `PLAN.md:10`). | Sonda připojí `WorldUploader` se standardními cestami `user://`; při dostupném endpointu zapíše `upload.cfg` do skutečné hry a **může rozběhnout i stávající frontu odesílání skutečného kolejiště pod ID sondy**. | Bezpečnostní riziko zásahu do skutečných uživatelských dat a fronty na PC (porušuje invariant izolace `user://`). | **Přesunout před etapu IV (do Maintenance II):** ještě před připojením uploaderu izolovat cestu konfigurace (`upload.cfg`), adresář fronty i cestu starých přihlašovacích údajů do dočasné složky (samotné omezení na Android izolaci nezajistí). | **S** | Vysoký (bezpečnost dat) / **Potvrzeno** | Nízké | Cílené spuštění sondy proti dočasné složce + ověření nedotčeného `user://` |

---

## 5. Audit efektivity AI a dokumentace

### 5.1 Měření povinného a běžně načítaného kontextu

| Soubor | Velikost | Znaků | Řádků | Slov | Kdy se načítá dnes | Problém |
|---|---:|---:|---:|---:|---|---|
| `AGENTS.md` | **13,1 KiB** | 12 124 | 96 | 1 754 | **Každý tah každého agenta** (v Antigravity + Relay worktree **2× = 26,8 KiB**!) | 46,3 % obsahu (6,2 KiB) tvoří doménové procedury (Family Link 1,9 KiB, Úklid 1,5 KiB, LOD/sezóny 1,4 KiB, Vydání 1,4 KiB) + detailní test helpery (3,1 KiB). |
| `work/ai-workflow.md` | **17,6 KiB** | 16 372 | 64 | 2 363 | Povinně pro každého vedoucího před zásahem do kódu; čtou i pracovníci | `## Hierarchické řízení agentů v Relay` má **10,4 KiB** hustého textu; duplikuje pravidla komunikace/předání z `AGENTS.md`. |
| `CLAUDE.md` | **3,1 KiB** | 2 887 | 29 | 389 | Automaticky v Claude Code | Duplikuje pravidla `AGENTS.md` a `work/ai-workflow.md`; mapa 5 souborů na ř. 10–14 je **zastaralá** (chybí `roads`, `road_traffic`, `walkways`, `boat`, `building_aids`, `view3d`, `world_state`). |
| `PLAN.md` | **22,5 KiB** | 21 009 | 144 | 2 918 | Často při plánování | Velmi husté odstavce (včetně detailních historických čísel z listopadu, které už jsou v `work/`). |
| `README.md` | **18,0 KiB** | 17 160 | 184 | 2 130 | Čtení vývojových příkazů | Sekce `## Vývoj` má **13,0 KiB (71 % souboru)** — dlouhé prózové bloky příkazů. |
| `docs/hrani.md` | **41,8 KiB** | 38 488 | 110 | 6 274 | Při úpravě popisu funkcí | Jeden 42 KiB soubor bez podrobného obsahu na začátku; agent čte hodně řádků kvůli jedné větě. |
| `work/` (114 souborů) | **2 602 KiB** | — | — | — | Při hledání kontextu | Není rozlišeno, které dokumenty jsou aktivní referencí vs. uzavřeným historickým experimentem. |

*Orientační přepočet českého UTF-8 textu (~3–3,5 znaku na token): samotné `AGENTS.md` + `work/ai-workflow.md` stojí vedoucího agenta **~8–9,5 tis. vstupních tokenů** (v Antigravity s duplicitním worktree `AGENTS.md` **~12–13 tis. tokenů**) ještě před otevřením prvního souboru kódu.*

### 5.2 Rozdíly načítání instrukcí mezi nástroji (kritické omezení)

Optimalizace nesmí předpokládat funkce, které má jen jeden nástroj:

| Nástroj | Co načítá automaticky (podle verze a konfigurace) | Podpora modulárních pravidel | Riziko / na co dát pozor |
|---|---|---|---|
| **Codex CLI** | Od pracovního adresáře směrem ke kořenu hledá `AGENTS.md` / `AGENTS.override.md` | Ano (adresářové `AGENTS.md`) | Nepřečte `.claude/rules/` ani `CLAUDE.md`. |
| **Claude Code** | Kořenový `CLAUDE.md` (+ líně podadresářové `CLAUDE.md` a `.claude/rules/*.md` s `paths:`); novější verze mají i vlastní fallback na `AGENTS.md` | Ano (`@AGENTS.md` import, `.claude/rules/`) | Obyčejný markdown odkaz v `CLAUDE.md` vyžaduje extra otevření souboru agentem — proto použít přímo **`@AGENTS.md`** a odstranit zduplikované odstavce. |
| **OpenCode** | Kořenový `AGENTS.md` (fallback `CLAUDE.md`), případně `opencode.json` | Omezené (spoléhá na `AGENTS.md` + explicitní čtení) | Nepřečte `.claude/rules/`. |
| **Antigravity** | Injektuje `AGENTS.md` ze **všech aktivních workspace** do `<user_rules>` | Vlastní skills/rules, ne `.claude/rules/` | **Potvrzený overhead:** v Relay worktree jsou aktivní oba workspace (`git/vlacky` i worktree), takže se `AGENTS.md` injektuje **2×**! Zkrácení kořenového `AGENTS.md` má proto v Antigravity **dvojnásobný efekt**. |
| **Relay** | Předává prompt vedoucího do vybraného agenta; samo instrukce repozitáře nevkládá | Prostřednictvím zadání od vedoucího | Read-only vlákna na Windows mohou mít blokovaný `git`/`shell` (ověřeno v tomto auditu u Claude Haiku i v review Etapy G) → vedoucí musí předat diff/cestu. |

**Závěr pro cross-tool návrh:** Společným jmenovatelem všech 5 nástrojů je **stručný kořenový `AGENTS.md`** + explicitní povinnost načíst příslušnou **tematickou příručku v `docs/dev/` před danou akcí** + **tenký `CLAUDE.md` s `@AGENTS.md`** bez duplikování pravidel. Před nasazením v Maintenance II je nutné v čerstvých vláknech **ověřit po jednotlivých klientech** (samostatně i přes Relay u vedoucího i pracovníka), jaké instrukce skutečně dostávají.

### 5.3 Pozorovaná neefektivita z reálných vláken (důkazy z `0.30.0`)

Prohlídka skutečných nedávných vláken (Etapa G: pracovník `c2b02c66`, review `b573ca61`) a tohoto auditu odhalila konkrétní zdroje plýtvání tokeny a časem:
1. **Opakovaný průzkum bez mapy architektury:** V zadání Etapy G musel vedoucí ručně vypisovat ~10 KiB interních názvů (`world._roads.network.candidates`, `Walkways._build_graph`, `_finish_walkway`, `RoadSidewalks.OVERSHOOT`), protože neexistuje `ARCHITECTURE.md` ani index subsystémů. Pracovník i reviewer přesto museli otevírat 263 KiB `main.gd` a 222 KiB `building_test.gd`.
2. **Nezaručená připravenost čerstvého worktree:** Jak prokázal náš vlastní běh v novém Relay worktree, `tests/run.ps1` bez předchozího `--import` selže na všech 11 sadách po 210 s timeoutu (chyba `preload("res://sounds/pop.wav")`). To zbytečně pálí tahy i tokeny při každém novém pracovním vlákně.
3. **Opakované plné běhy testů bez cíleného filtru:** V Etapě G spouštěl pracovník celý `Full` (110 s) + `Story` + `Village` (288 tis. kontrol) **dvakrát** (před review a po drobné opravě po review), přičemž nelze jednoduše spustit cílenou podmnožinu scénářů v `advanced_play_test.gd` či `building_test.gd`.
4. **Dlouhá vlákna vs. čistý kontext:** Dlouhá vlákna vedoucího napříč více etapami (např. jedno vlákno pro Etapu F i G) nesou rostoucí kontext předchozí etapy v každém dalším tahu; i s prompt cachingem se platí opakované čtení zastaralých diffů a dlouhých výstupů nástrojů. Nové vlákno na novou etapu s 10řádkovým předáním ze `work/` nebo `PLAN.md` je výrazně levnější.
5. **Velké výstupy nástrojů a chytáky Windows:** Selhání testu v `run.ps1:139` vypíše jen posledních 60 řádků bez shrnutí selhavších kontrol; PowerShell 5.1 opakovaně zapisuje UTF-8 BOM (viz commit `70d143c` a ruční binární kontroly v Etapě G), což není hlídané v `run.ps1`.
6. **Prompt caching a telemetrie:** Prompt caching (Claude, OpenAI/Codex, Gemini, DeepSeek) nejvíce těží ze **stabilního prefixu** — proto by se kořenový `AGENTS.md` měl měnit zřídka a dynamický obsah (`PLAN.md`, generovaná mapa) by neměl být vkládán do začátku systémových instrukcí. Měření cache hitů a tokenů přes Relay MCP dnes **není dostupné** (viz sekce 8).

### 5.4 Návrh cílové struktury instrukcí a navigace (Maintenance II)

**Princip: 0 oslabení povinných pravidel (bezpečnost, testy, delegování, Family Link, vydání), ~60 % úspora stálého kontextu.**

1. **Zštíhlit `AGENTS.md` z 13,1 KiB orientačně na ~5–6 KiB (bez tvrdého stropu na úkor jasnosti pravidel; v Antigravity worktree ušetří ~14–16 KiB na tah):**
   - Ponechat v kořenu **všechny tvrdé invarianty bez jakéhokoli oslabení**:
     - původní spouštěč: vedoucí (nebo kdo rozhoduje o delegování) **načte `work/ai-workflow.md` před prvním zásahem do kódu** (ne až „před delegováním“),
     - povinná delegace rizikových změn (sdílená simulace, architektura, ukládání, složitá geometrie),
     - zákaz automatického čerpání placených kreditů / Extra Usage a zákaz mergování či vydávání bez výslovného souhlasu uživatele,
     - izolace skutečných dat (`user://` se nikdy nepřepisuje, logy/screenshoty jen do `%TEMP%\vlacky-*`),
     - pravidla volby testovacích profilů + povinný `--import`/`.uid`/`.import` u nových skriptů/assetů,
     - `-KeepInstalled` a `-Device` pro Android benchmarky (Family Link) a P95 limity,
     - směr hry, pravidla komunikace/předání a **povinnou směrovací tabulku „Před akcí X povinně načti `docs/dev/<téma>.md`“**.
   - Detailní postupy (rozpis testovacích helperů, detailní Family Link a Tailscale postup, krok za krokem úklid temp/worktrees, detailní vydávací checklist a sezóny/LOD tabulka) přesunout do kompaktních témat pod **`docs/dev/`**:
     - `docs/dev/testing.md` (profily, `TestSupport`, simulace, kdy co spouštět),
     - `docs/dev/android-perf.md` (Family Link, `-KeepInstalled`, `-Device`, Moto G73 Tailscale, P95 limity),
     - `docs/dev/release-and-hygiene.md` (vydání, CHANGELOG pravidla, úklid temp/worktrees, sezóny & LOD checklist).
   - Každý z těchto 3 souborů má mít jen ~1,5–2,5 KiB a **jeden zdroj pravdy** (odstranit duplikáty z `README.md` a `CLAUDE.md`).
2. **Zštíhlit `CLAUDE.md` z 3,1 KiB na ~0,6 KiB:**
   - Použít přímo **`@AGENTS.md`** (automatické vložení v Claude Code bez nutnosti extra čtení) + jen Claude-specifické rozdíly (delegování přes Relay `start_threads` místo nativních subagentů); odstranit zastaralou 5souborovou mapu a zduplikované odstavce.
3. **Rozdělit a zkrátit `work/ai-workflow.md` (17,6 KiB → ~7 KiB vedoucí + ~1 KiB předání):**
   - Převést 10,4 KiB prózových odstavců v `## Hierarchické řízení` do přehledné tabulky pravidel (model/effort, výpočet rezervy tempa, Antigravity 3rd-party pool, fallback, podklady pro read-only review). Pracovní agent už nemusí číst 18 KiB dokument — pravidla předání má v 5 řádcích `AGENTS.md`.
4. **Vytvořit ruční `ARCHITECTURE.md` (~3,5–4,5 KiB) v kořenu + 20řádkový `work/INDEX.md`:**
   - Jediná stručná navigační mapa: 9 subsystémů → vstupní soubory → vlastnictví dat (`WorldState` vs. odvozené cache) → mapa sekcí `main.gd` → jak přidat novou stavbu/vozidlo/uložené pole → odkaz na testovací profily. Nahrazuje zastaralý `work/world-state.md` (který se buď aktualizuje s odkazem na `ARCHITECTURE.md`, nebo archivuje).
   - `work/INDEX.md` bez mazání 114 historických studií přehledně oddělí aktivní referenční dokumenty od uzavřených experimentů.
5. **Automatický generátor mapy až po doložení potřeby (ne povinný `--check` na řádky/metody v CI):**
   - Povinný CI `--check` nad počty řádků, metodami a `preload`y by při každé běžné úpravě kódu vytvářel trvalou šumovou režii.
   - Začít výhradně ruční, stabilní `ARCHITECTURE.md` + `work/INDEX.md`; případný generátor přidat až tehdy, ukáže-li se v praxi potřeba, a jakoukoli kontrolu omezit jen na stabilní fakta (např. shoda `world_store.VERSION` nebo seznam subsystémů).

---

## 6. Audit testů, nástrojů a CI

### 6.1 Testy (`tests/` — 53 souborů, 39 661 řádků)

- **Růst oproti `work/test-suite-report.md` (2026-11-07):**
  - `Full`: **1 066 kontrol (10 sad, 10,01 s) → 6 059 kontrol (11 sad, 110,80 s; součet běhů sad 218,52 s)** (+468 % kontrol, +1007 % celkového času).
  - `Quick`: **380 kontrol (4,81 s) → 1 692 kontrol (26,64 s)** (+345 % kontrol, +454 % času).
- **Kritická zjištění (potvrzeno měřením a inspekcí):**
  1. **Sériový monolit `tests/advanced_play_test.gd` (594,7 KiB, 10 910 L, 2 973 kontrol, 110,75 s):** zabírá **99,9 % celkového času `Full`**. Ostatních 10 sad má součet 107,77 s a skončí na zbývajících 2 workerech, kteří pak půl běhu stojí. Protože celkový součet všech 11 sad je **218,52 s**, teoretické minimum při 3 workerech a beze změny časů scénářů je **72,84 s** (realistický cíl po změření časů scénářů a vyváženém rozdělení na 3–4 tematické sady: **~75–85 s**, tedy −25 až −32 % času při 3 workerech bez ztráty pokrytí `Quick`, `Play` i `Full`, a 4× menší kontext při editaci testu; další zrychlení vyžaduje `-Jobs 4` nebo optimalizaci pomalých scénářů). **Rozdělení a diagnostika patří před rizikové architektonické refaktoringy!**
  2. **Fresh-worktree import trap v `tests/run.ps1` (P1, pracnost S):** v čerstvém worktree bez dokončeného importu selžou všechny paralelně spuštěné sady na `preload("res://sounds/pop.wav")` a visí až do timeoutu (210 s). Oprava: až **po** kontrole chybějících `.uid`/`.import` spustit rychlou kontrolu připravenosti importu (nestačí pouhá existence prázdné/neúplné `.godot/imported/` — např. ověřit importovaný artefakt nebo provést `--headless --path . --import` s vlastním časovým limitem a okamžitým výpisem chyby; studený import trvá 9,4 s).
  3. **Slabá diagnostika selhání a chybějící filtrování scénářů (P1, pracnost S–M):** funkce `_check(ok, label)` nevypisuje název scénáře ani `expected vs actual` a `run.ps1:139` tiskne jen posledních 60 řádků logu (při selhání v polovině běhu musí AI otevírat celý temp log). **Prioritně opravit diagnostiku selhání**, až poté přidat obecný `-Filter <pattern>` (dnes existuje jen ~20 ručních `--*-only` flagů uvnitř `advanced_play_test.gd:73-91` a `view_test.gd:26-77`, před nimiž navíc vždy běží úvodní blok `:18-62`).
  4. **Duplicitní testovací helpery a chybějící UTF-8 BOM kontrola (P2, pracnost S–M):** `_check`, `_screen`, `_stroke`, `_mouse`, `_touch` se opakují v `advanced_play_test.gd`, `building_test.gd` a `story_simulation_test.gd`; `loading_test.gd` a `station_placement_test.gd` stále instancují `main.tscn` ručně místo `TestSupport.fresh_world`. Do rychlé předletové kontroly v `run.ps1:70-93` lze za <100 ms přidat kontrolu UTF-8 BOM na `.gd` souborech.
  5. **Průzkumné simulace (`Simulation`, `Story`, `Play`/`Village`):** architektura se zápisem `progress.json` před krokem, `--replay` a `--self-test` je velmi dobrá. Zůstávají 3 potvrzené otevřené body z `PLAN.md:18-23`: nedeterministické `while world.view_mode.preparing` v `tests/simulation/play_gesture.gd:159-167`, `Village` seed 2026 (`replay_divergence` krok 12) a `Village` seed 101 (`car_stalled` krok 20).

### 6.2 Nástroje (`tools/`, `experiments/`) a CI (`.github/workflows/`, `server/upload-worker`)

- **CI duplicita (P2, pracnost S):** `tests.yml` i všechny 3 paralelní joby v `nightly.yml` pokaždé znovu stahují celý Godot 4.7.2 a spouštějí plný `--import` bez cache (`actions/cache` na stažený Godot archiv v `tests.yml`/`nightly.yml` ušetří čas a síť; `release.yml:41` ponechat záměrně bez cache pro čistotu vydání).
- **Nános jednorázových skriptů v `tools/` (P2, pracnost S):** z 39 `.gd` skriptů v `tools/` je **14 aktivně odkazovaných**, **21 jen historických z `work/`** a **4 zcela osiřelé** (`left_turn_capture.gd`, `road_sign_capture.gd`, `shore_capture.gd`, `tap_crossing_capture.gd`). Protože `tools/` nemá `.gdignore`, všech 25 starých skriptů zpomaluje `--import` a vyžaduje `.uid`. Navíc `tools/upload_probe.gd` na PC zapisuje do reálného `user://` (`PLAN.md:10`).
- **Osiřelé experimenty (P2, pracnost S):** v `experiments/` (42 `.gd`, 7 914 L) je 8 skriptů bez odkazu v kódu, README ani `tools/` (`build_probe.gd`, `sync_probe.gd`, `bake_detail_models.gd`, `forest_benchmark.gd`, `character_capture.gd`, `road_surface_probe.gd`, `tunnel_surface_probe.gd`, `texture_proposal.gd` + rodič `lod_proposal.gd`). Doporučení: po potvrzení, že se nepoužívají ručně, archivovat nebo odstranit (po přesunu helperu pro `tests/painted_view_checks.gd:86`).
- **`server/upload-worker` (P2, pracnost S):** 4 high vulnerabilities hlášené `npm ci` jsou pouze v `devDependencies` (`wrangler`, `vitest`, `@cloudflare/vitest-plugin`) — bez přímého runtime dopadu na produkční worker, ale je vhodné aktualizovat `package-lock.json` a ověřit `vitest` + `tsc`.

---

## 7. Posouzení výkonu hry

### 7.1 Poslední srovnatelná měření

| Zařízení (Cíl P95) | Datum, revize & zdroj | Scéna / profil | Režim časování & metodika | P95 (průměr) | Stav vůči limitu |
|---|---|---|---|---|---|
| **Galaxy Tab A7** (≤ 40 ms) | 2026-12-05, pracovní strom (`work/christmas-a7-perf.md:97-128`) | `gameplay_christmas`, `regular` (zima A / vánoce B) | **Skutečný provoz**, 1 běh na případ, guard 0/0 | A: 31,15–34,84 ms; B: 33,40–**36,25 ms** (avg 26,3–30,0) | **Splněno** (rezerva 3,75 ms) |
| **Galaxy Tab A7** (≤ 40 ms) | 2026-12-04, jiná revize (`work/christmas-a7-perf.md:49-66`) | `gameplay_christmas`, `stress` (32 aut, 5 vlaků) | **Skutečný provoz**, pojistka **guard 1/1 aktivní** | **83,07–88,86 ms** (avg 59,1–64,8) | **Nesplněno** (extrémní zátěž) |
| **Galaxy Tab A7** (≤ 40 ms) | 2026-12-01, `acbe51c` vs `577c50d` (`PLAN.md:30`) | `gameplay` parkoviště po přednosti vlevo | **Skutečný provoz** | 39,8 → **41,8 ms** | **Hraničně nad limit** (+1,8 ms) |
| **Galaxy Tab A7** (≤ 40 ms) | 2026-11-26 (`work/building-aids.md:189-212`) | 2D stavění (`stress`) — oddělené úlohy: chodník / lampy / dlouhý tah silnice / auto-chodníky | **Skutečný provoz** (A/B `RoadSidewalks.plan()` samo přidalo +3 až +9 ms/snímek) | Chodník 20,5–23,2; lampy 23,2–24,9; **dlouhý tah silnice 106,8–128,3 ms**; **auto-chodníky 86,9–88,6 ms** | Chodník/lampy OK; **obě silniční 2D úlohy nad limit** |
| **Moto G73 5G** (≤ 33,3 ms) | 2026-11-28 (`work/3d-phone-large-world.md:183-199`, `PLAN.md:34`) | Velký 3D svět (`large-3d`, malované masky) | **Skutečný provoz** (strop 30 FPS; asynchronní doplnění masek po zobrazení **1,24 s**, historická synchronní stavba 4,97 s) | Zblízka **38,4–39,9 ms** (avg 33,3); kabina **44,5–45,6 ms** (avg 33,6–34,1) | **Nesplněno** |
| **Moto G73 5G** (≤ 33,3 ms) | 2026-11-21, `0.19.1` (`work/fog-cost.md:50-52`) | `gameplay` `regular` / `stress` | **Skutečný provoz** | Většina 19,7–33,0 ms; `regular` nadhled **33,7 ms**, `stress` kabina **34,5 ms** | **Těsně nad limit** |
| **PC** (≤ 33,3 ms) | 2026-11-09 (`work/simulation-performance.md:3-20`) | Headless simulace `stress` / `regular` | **Pevný krok 1/60 s** (pouze diagnostika) | `stress` 2,31 ms/krok; `regular` silnice 0,42 ms/krok | **Celkový herní P95 na PC nezměřen** |

*Poznámka k interpretaci:* jednotlivé řádky pocházejí z různých revizí a část z jednoho běhu na případ; v Maintenance V proto bude nutné přeměřit stejné scény na zvoleném základu (vždy s `-KeepInstalled` a `-Device`).

### 7.2 Oddělení prokázaných úzkých hrdel, pravděpodobných problémů a hypotéz

- **Prokázaná úzká hrdla (podložená měřením):**
  1. **GPU fill rate (počet pixelů) na A7 i Moto G73:** −44 % pixelů ušetří −5,3 ms na A7 (`work/gpu-cost.md:34`) a −8,4 ms na Moto G73 (`work/3d-phone-large-world.md:32-36`). Hlavní viníci: disky louky `flatdisc`, boxy `slab`, sluneční stín zblízka na PowerVR a overdraw vzdálených hájků.
  2. **Mlha v GL Compatibility na Adreno 610 (A7):** +8–9 ms avg / +15–17 ms P95 nezávisle na hustotě (`work/fog-cost.md:14-26`); dnes tlumeno 85 % rozlišením.
  3. **2D náhled dlouhých tahů silnic na A7:** dlouhý tah silnice dosahuje **106,8–128,3 ms** a tah s automatickými chodníky **86,9–88,6 ms** (v A/B samotný `RoadSidewalks.plan()` přidal +3 až +9 ms/snímek, hlavní zátěž je opakovaná triangulace v `BatchCanvas`, `work/building-aids.md:172,189-213`).
  4. **Přestavba 3D a stínové masky:** na Moto G73 trvala historická synchronní studená stavba velkého světa **4,97 s** (`ground_shadows` 3,73 s na 389 dlaždicích); po přesunu masek na pracovní vlákna po zobrazení trvá doplnění masek **1,24 s** (`3d-phone-large-world.md:193-199`); na A7 trvá úprava 1 buňky 1,0–1,3 s (`PLAN.md:36`).
- **Pravděpodobné problémy (silná strukturální indikace):**
  1. **Kvadratická složitost O(n²) u úhlopříčných chodníků** (`cells.has()` v `walkways.gd` / `walkway_crossings.gd`, `PLAN.md:108`) — řešeno v rámci nálezu **A4** (`grid_cells.gd`).
  2. **Škálování hustého provozu (`N·T` dotazy odstupů a přednost vlevo)** — `stress` na A7 vyrostl na 83–89 ms a parkoviště přešlo 40 ms na 41,8 ms (`PLAN.md:30`, `cpu-cost.md:148`).
  3. **2D dávkování při oddálení** — střídající se `draw_*` příkazy se neslučují (`simulation-performance.md:42`).
- **Hypotézy vyžadující nejdřív měření (neoptimalizovat naslepo!):**
  1. Nezměřený CPU zbytek ≈ 4,6–5,0 ms ve `stress` na A7 mimo sondy (`work/cpu-cost.md:40`, `PLAN.md:29`).
  2. Rozpad +1 ms CPU po přednosti vlevo na A7 mezi `road_traffic.gd` a přepínáním světel ve 3D (`PLAN.md:30`).
  3. Přesná příčina ceny mlhy na Adreno 610 (shader varianty / state changes — vyžaduje RenderDoc/AGI nebo cílený shader test).
  4. Ojedinělé půlsekundové 2D snímky u zahrady i bez ní (`PLAN.md:106`).
  5. Chybějící měření na Moto G73 pro vánoční mód, 2D stavební pomůcky (včetně 45° mřížky), plavbu po potocích a delší kabinu s maskami.

---

## 8. Dostupná výchozí měření (Baseline `4bca66f`)

### 8.1 Reprodukovatelný lokální baseline testů (Windows, Godot 4.7.2 console, 3 workery)

| Běh | Kontroly | Selhání | Celkový čas | Kritická sada | Report (`%TEMP%`) |
|---|---:|---:|---:|---|---|
| Čerstvý worktree `--import` | — | 0 | **9,42 s** | — | Bez importu `run.ps1` visí 210,57 s (11/11 timeout) |
| `tests/run.ps1 -Profile Full` | **6 059** | 0 | **110,80 s** (součet sad **218,52 s**, teoretické minimum při 3 workerech **72,84 s**) | `advanced_play`: **110,75 s** (2 973 kontrol); `building`: 24,01 s; `view`: 19,03 s; `world_store`: 18,46 s; `world_input`: 15,25 s; `zoom`: 10,31 s; `erasing`: 4,75 s; `track_connections`: 4,65 s; `continuous_erasing`: 4,38 s; `loading`: 3,47 s; `station_placement`: 3,46 s | `vlacky-tests-b477a60dd3784910aeee52f8dc2ee3f2\results.json` |
| `tests/run.ps1 -Profile Quick` | **1 692** | 0 | **26,64 s** | `building`: 22,06 s (970); `world_store`: 17,92 s (315); `world_input`: 13,74 s (239); `advanced_play (smoke)`: 5,13 s (92); `continuous_erasing`: 4,48 s (76) | `vlacky-tests-47948b076b2e4b51b6f73f2b51428fae\results.json` |

### 8.2 Metriky struktury, vazeb a churnu (`4bca66f`)

- **Velikost kódu:** 273 `.gd` (103 653 L), z toho `scripts/` 138 (50 825 L), `tests/` 53 (39 661 L), `experiments/` 42 (7 914 L), `tools/` 39 (5 226 L).
- **Velikost povinného AI kontextu:** `AGENTS.md` 13 406 B (Antigravity worktree efektivně 26 812 B) + `work/ai-workflow.md` 17 998 B + `CLAUDE.md` 3 157 B = **34 561 B** (vedoucí v Antigravity + Relay worktree načítá ~44,8 KiB pravidel).
- **Vazby v `scripts/`:** `main.gd` 74 `preload`/`load`; **1 114** přímých přístupů `world._*` ve 46 souborech; **3 cykly** v preload grafu (všechny přes `boat.gd → view3d/world_view.gd`).
- **Git churn (posledních 180 commitů, 43 opravných):** nejčastěji opravované soubory jsou `tests/advanced_play_test.gd` (16 fix / 23 celkem), `tests/building_test.gd` (14 / 34), `scripts/main.gd` (12 / 30), `scripts/road_traffic.gd` (**11 / 12**), `scripts/building_aids.gd` (5 / 11).

### 8.3 Telemetrie AI agentů a kvót předplatných

| Metrika | Dostupnost v Relay / u providerů | Zaznamenaný stav při tomto auditu (`2026-12-06`) |
|---|---|---|
| Kvóty Codex (`usage_limits`) | Dostupná (`weekly %`) | Před delegací: `75 %` (reset 3d 22h) → po 3 analýzách: `75 %` (šetřeno na finální review) |
| Kvóty Claude Pro (`usage_limits`) | Dostupná (`session %`, `weekly %`) | Před: `67 %` session / `76 %` weekly → po 1 read-only auditu (Haiku 5.5 High): `72 %` (+5 p.b. session) / `76 %` weekly |
| Kvóty OpenCode Go (`usage_limits`) | Dostupná (`session %`, `weekly %`, `monthly %`) | Před: `0 %` / `1 %` / `77 %` → po 1 read-only auditu (DeepSeek V4.1 Flash High): `0 %` / `1 %` / `77 %` (<1 p.b. změny) |
| Kvóty Antigravity (Gemini + 3rd-party) | **Nedostupné přes `usage_limits`** | Neznámé (uživatel může doplnit snímkem z oficiálního UI) |
| Vstupní / výstupní / cached tokeny za vlákno | **Nedostupné přes Relay MCP** | Nejsou vystavené v `find_threads` ani `read_thread`; lze měřit až přes oficiální statistiky / lokální protokoly jednotlivých CLI (Claude Code, Codex) nebo export z Relay UI, pokud jej Relay nabízí |
| Počet načtených souborů, volání nástrojů, opravných iterací | **Částečně nedostupné přes Relay MCP** | V `read_thread` vidíme jen zprávy a počet iterací (např. Etapa G: 1 implementace + 1 review + 1 kolo oprav = 2 iterace), ne počty interních `Read`/`Grep` volání |

### 8.4 Reprezentativní vývojové úlohy pro srovnání před / po (Maintenance V)

Pro objektivní srovnání efektivity AI v Maintenance V (experimentální cíl: **−20 až −30 % celkové spotřeby tokenů při zachování nebo zvýšení kvality**) navrhujeme 4 pevné, předem specifikované úlohy prováděné v dočasných neslučovaných worktree. **Přesný vstup, fixture a akceptační kritéria pro T1–T4 je nutné zamrazit ještě před začátkem Maintenance II.**

| # | Úloha (náročnost) | Přesný vstup & akceptační kritéria (k zamrazení před II) | Rozsah ověření | Co měří |
|---|---|---|---|---|
| **T1** | Drobná lokální oprava validace v `walkway_crossings.gd` (**S**) | Konkrétní předem připravený selhávající scénář v `building_test.gd` (reprodukce konkrétního okrajového případu auto-přechodu) → musí projít bez regrese ostatních kontrol. | Cílená sada (`building`) | Dopad štíhlého `AGENTS.md`, `ARCHITECTURE.md` a vylepšené diagnostiky testů na malém úkolu. |
| **T2** | Nová volitelná vlastnost v `WorldStore` + `Zpět/Znovu` (**M**) | Starý uložený svět (fixture) bez nového pole + přesně určená výchozí hodnota po načtení, změna, uložení, reload a undo/redo sekvence. | `Saving` + `UI` | Přínos sjednocení polí mezi `world_store` a `history_state` a zmenšení „change amplification“. |
| **T3** | Drobný nový vizuální prvek ve 2D/3D, 4 obdobích a liště (např. lavička) (**M–L**) | Stejná obrazová kritéria pro 4 roční období (2D i 3D) se zapnutým herním LOD (`model_lod_enabled = true`) a definovanou pozicí v liště. | `UI` + `view` + 2D/3D rendery | Dopad `ARCHITECTURE.md`, sdílených konstant staveb/ikon a čistších 3D pravidel. |
| **T4** | Diagnostika a oprava chyby simulace/dopravy včetně nezávislého review (**L**) | **Pozor na překryv s etapou IV:** buď zmrazená reprodukce (např. `Village` seed 101 před opravou v IV), nebo — pokud IV tento `car_stalled` mezitím vyřeší — náhradní samostatný reprodukovatelný bug stejné náročnosti se stejným zadáním pro větev před/po. | `Full` + `Story` + replay | Celkovou dobu, počet iterací, rychlost `Full` a čitelnost `road_traffic.gd`. |

**Protokol srovnatelnosti a omezení měření:**
- **Oddělení vlivů:** (a) čistý přínos instrukcí a `ARCHITECTURE.md` měřit A/B nad **stejným kódem a stejným test runnerem** (před vs. po Maintenance II); (b) celkový efekt Maintenance II–IV měřit na kompletních úlohách v opakovaných párech ve **střídavém pořadí** (před/po, po/před) se stejným modelem, reasoning effortem a stejným nezávislým review.
- **Primární vs. vedlejší metriky:** primárně vykazovat zvlášť **vstupní, výstupní a cachované tokeny vedoucího i pracovníků** (z oficiálních statistik/logů CLI, kde jsou dostupné; jinak výslovně označit jako nedostupné), počet review nálezů (P1/P2/P3) a počet opravných iterací; `usage_limits` a wall-clock čas brát jako vedlejší metriky.
- **Známá omezení:** stav serverového prompt cache se může lišit; `usage_limits` má granularitu 1 %; nedeterministické rozdíly v cestě modelu vyžadují posuzovat trend přes všechny páry, nikoli jediné měření.

---

## 9. Doporučený plán dalších etap

Pořadí je navržené tak, aby **nejdřív odstranilo bezpečnostní riziko sondy, snížilo cenu kontextu a posílilo testy ještě před rizikovými architektonickými zásahy**:

### Maintenance II – AI Context, Safety & Test Foundation *(pracnost: M, riziko: nízké)*
1. **Bezpečnost dat (`A12`, P1):** izolovat `tools/upload_probe.gd` před připojením `WorldUploader` (vlastní dočasná cesta konfigurace, fronty i starých přihlašovacích údajů, aby nikdy nezasáhl do `user://` skutečné hry).
2. **AI instrukce (s ověřením po klientech):** zštíhlit kořenový `AGENTS.md` (orientačně ~5–6 KiB) při 100 % zachování původních tvrdých pravidel (včetně načtení `work/ai-workflow.md` před prvním zásahem do kódu, povinné delegace, schvalování, izolace dat, testů a `-KeepInstalled`/`-Device`); detailní příručky přesunout do `docs/dev/{testing,android-perf,release-and-hygiene}.md` s povinným spouštěčem; v `CLAUDE.md` použít `@AGENTS.md`; zkrátit `work/ai-workflow.md` do přehledné tabulky. V čerstvých vláknech ověřit, co skutečně dostávají Codex CLI, Claude Code, OpenCode, Antigravity a Relay.
3. **Ruční navigace v repozitáři:** vytvořit `ARCHITECTURE.md` (~4 KiB) + `work/INDEX.md` + aktualizovat (nebo propojit) `work/world-state.md` na `VERSION 40` a aktuální API. *(Automatický generátor mapy zatím nezavádět — viz poznámka v sekci 5.4.)*
4. **Spolehlivý test runner a rozdělení monolitu před refaktoringy:**
   - v `tests/run.ps1`: po kontrole `.uid`/`.import` přidat bezpečnou kontrolu/spuštění `--import` s časovým limitem a jasným výpisem chyby, přidat rychlou kontrolu UTF-8 BOM na `.gd`, a **přednostně vylepšit diagnostiku selhání** (název scénáře, přehled selhavších kontrol na konci běhu);
   - změřit časy scénářů v `tests/advanced_play_test.gd` (10 910 L) a vyváženě jej rozdělit na 3–4 tematické sady při zachování plného pokrytí `Quick`, `Play` i `Full` (realistický cíl při 3 workerech ~75–85 s oproti 110,80 s) + sjednotit duplicitní test helpery do `test_support.gd`; volitelný `-Filter` doplnit až navazujícím krokem.
5. **Zamrazit vstupy a kritéria pro T1–T4** (a provést A/B měření samotných instrukcí, pokud se uživatel rozhodne měřit).

### Maintenance III – Architecture & Maintainability *(pracnost: M–L, po malých samostatných větvích)*
- **Vlna III-A (nízké riziko, rychlé čistky):**
  1. Rozpojit preload cyklus `boat.gd → view3d/world_view.gd` přes neutrální `SCALE` a sdílenou wake geometrii (**A1**).
  2. Odstranit mrtvé 3D experimentální větve (HLOD v1, `character_levels`, přemístit test helper z `experiments/` do `tests/`) (**A3**).
  3. Zavést pilot `Main.is_editing()`, přejmenovat 3 druhy `crossings`, přidat `assert(model == world_state)`, opravit sekční komentáře v `main.gd` (**A2, A9**).
  4. Lokálně odstranit kvadratické `cells.has()` v `walkways.gd` a `walkway_crossings.gd` při zachování pořadí výsledku a změřit dlouhý uložený tah; sdílet jen prokazatelně shodné supercover varianty (**A4**).
  5. Sdílené konstanty pro druhy staveb, ikony, `device_profile.gd` pro GPU a `Weather.is_cloudy()` (**A7**).
- **Vlna III-B (střední riziko, po vlně III-A):**
  6. Zúžit `world._*` úzkými veřejnými dotazy přímo u vlastníků dat (`WorldState`/`Main`) a typováním `world` v 3D/UI (bez zavádění paralelní vrstvy `WorldServices`), plus společné pomocníky jen pro editace se shodnými účinky (**A2, A9**).
  7. Přidat paritní test (starý save → reload → undo/redo) mezi `world_store.gd` a `history_state.gd` a sdílet jen popis polí se stejnou sémantikou (**A6**).
  8. Nahradit `render_profile` stringy typovanou konfigurací a uklidit statiky mutované experimenty (**A8**).
- **Vlna III-C (vyšší riziko, podmíněno přínosem a testy):**
  9. Zmapovat stávající regresní pokrytí 11 opravených případů v `road_traffic.gd`, doplnit mezery a extrahovat bezstavovou geometrii (`junction_geometry.gd`) + výpočet odstupu (`vehicle_spacing.gd`) (**A5**). Stavovou arbitráž (`JunctionArbiter`) a případné dělení `world_view.gd` / `infrastructure.gd` (**A10**) provést jen při doloženém konkrétním přínosu a plném ověření cache, živé synchronizace a renderů.

### Maintenance IV – Tooling, CI, Simulations & Measured Performance *(pracnost: M)*
1. **CI a nástroje:** přidat cache staženého Godotu do `tests.yml` a `nightly.yml` (`release.yml` ponechat bez cache); uklidit 25 jednorázových skriptů v `tools/` a 8 osiřelých v `experiments/` (po souhlasu uživatele); aktualizovat `devDependencies` v `server/upload-worker`.
2. **Simulace:** opravit nedeterministické čekání `view_switch` v `tests/simulation/play_gesture.gd:159` a došetřit `Village` seed 2026 (`replay_divergence`) a seed 101 (`car_stalled`).
3. **Cílený výkon (pouze po měření):**
   - Na Galaxy Tab A7 oddělit `cpu_probe` u přednosti vlevo (+1 ms / parkoviště 41,8 ms) a došetřit ~5 ms CPU ve `stress` (`PLAN.md:29-30`); ověřit optimalizaci 2D náhledu dlouhých tahů silnic (106,8–128,3 ms).
   - Na Moto G73 doplnit chybějící měření (vánoční mód, 2D stavební pomůcky vč. 45°, delší kabina s maskami).

### Maintenance V – Verification *(pracnost: S–M)*
1. Přeměřit všechny metriky ze sekce 8 (velikost povinného AI kontextu, `Full`/`Quick` časy, počet `world._*` a cyklů, spolehlivost importu v čerstvém worktree).
2. Provést srovnání před/po na zmrazených úlohách **T1–T4** v izolovaných worktree (opakované páry ve střídavém pořadí).
3. Ověřit výkon hry na stejném základu na Galaxy Tab A7 (P95 ≤ 40 ms) a Moto G73 (P95 ≤ 33,3 ms) podle pravidel `-KeepInstalled` a `-Device`.
4. Uzavřít údržbové okénko zprávou a vyčistit `PLAN.md`.

---

## 10. Otevřená rizika, neověřené předpoklady a rozhodnutí pro uživatele

### Otevřená rizika a neověřené předpoklady
1. **Chybějící jemná tokenová telemetrie v Relay MCP:** bez exportu přesných tokenů z CLI/UI nelze u všech providerů (zejména Antigravity) ověřit cíl −20 až −30 % čistě z `usage_limits`. Bude potřeba buď číst nativní token statistiky v Claude Code / Codex, nebo porovnávat wall-clock čas, počet iterací a měřitelnou velikost vstupního kontextu.
2. **Skutečný dopad refaktoringu `road_traffic.gd`:** příčiny 11 oprav jsou potvrzené, ale rozdělení emergentní dopravní simulace nese vysoké regresní riziko a musí mu předcházet cílené testy.
3. **Ruční používání starých skriptů v `tools/` a `experiments/`:** 25 `.gd` v `tools/` a 8 v `experiments/` nemá aktivní odkaz v repozitáři, ale uživatel je může občas spouštět ručně.
4. **Nezměřené oblasti v tomto auditu:** neproběhlo nové měření na fyzickém Galaxy Tab A7 ani Moto G73; nebyla detailně ověřena shoda rozměrů vozidel/staveb mezi 2D a 3D ani úplná logika zápisu/konfliktů v `server/upload-worker/src/index.ts` (`store`/`put`).
5. **63 aktivních git worktrees a 80 lokálních větví (29 sloučených):** zvyšují spotřebu disku a kognitivní šum, ale patří převážně uzavřeným Relay vláknům a nesmí se mazat bez pokynu.

### Nezávislé review auditu (Codex Sol 6.2 Medium)
Audit a návrh etap prošly nezávislým statickým review (Codex Sol 6.2 Medium, vlákno `62361899`, pouze čtení proti `4bca66f`). Všech **9 potvrzených nálezů (2× P1, 6× P2, 1× P3)** bylo do tohoto dokumentu a do `PLAN.md` zapracováno: zachování původního spouštěče načítání workflow a ověření instrukcí po klientech (`@AGENTS.md`), povýšení izolace `tools/upload_probe.gd` do Maintenance II (`A12`), posun rozdělení `advanced_play_test.gd` a vylepšení diagnostiky před rizikové refaktoringy s realistickým teoretickým limitem 72,84 s při 3 workerech, rozdělení A4 bez slepého slučování odlišných mřížkových kontraktů, upuštění od `WorldServices` / globálního `after_edit(kind)` / povinného CI `--check` generované mapy, zpřesnění původu výkonnostních měření a zpřesnění metodiky T1–T4 i inventury `multiple_stations_enabled`.

### Rozhodnutí potřebná od uživatele před zahájením Maintenance II
1. **Schválení pořadí a rozsahu etap:** vyhovuje upravené pořadí **II (izolace `upload_probe`, AI kontext s ověřením po klientech, `ARCHITECTURE.md`, import/diagnostika/rozdělení `advanced_play_test.gd`) → III (architektura po vlnách A/B/C) → IV (CI cache, úklid `tools/`/`experiments/`, simulace a měřený výkon) → V (ověření)**?
2. **Struktura instrukcí (`AGENTS.md` → `docs/dev/*.md`):** souhlasíte se zštíhlením kořenového `AGENTS.md` (orientačně ~5–6 KiB při 100 % zachování všech tvrdých pravidel a spouštěčů), přechodem `CLAUDE.md` na `@AGENTS.md`, přesunem detailních procedur do 3 souborů v `docs/dev/` a vytvořením ruční `ARCHITECTURE.md` + `work/INDEX.md`?
3. **Hloubka refaktoringu v Maintenance III:** preferujete v prvním průchodu jen **Vlnu III-A + III-B** (nízké/střední riziko, vysoký okamžitý přínos pro lidi i AI) a **Vlnu III-C** (extrakce z `road_traffic.gd`, podmíněné dělení `world_view.gd`/`infrastructure.gd`) až po vyhodnocení?
4. **Úklid starých skriptů a větví:** smíme v Maintenance IV přesunout 25 historických `tools/*.gd` a 8 osiřelých `experiments/*.gd` do archivu pod `.gdignore` (nebo smazat)? A přejete si samostatně uklidit 29 sloučených lokálních větví?
5. **Referenční úlohy T1–T4 pro Maintenance V:** chcete ještě před Maintenance II zamrazit a změřit „před“ na všech 4 úlohách, nebo jen na menší dvojici (např. A/B instrukcí + T1/T2) kvůli spotřebě kvót?
