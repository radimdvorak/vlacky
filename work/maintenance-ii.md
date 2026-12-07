# Maintenance II – Výsledková zpráva

**Datum:** 2026-12-07  
**Referenční revize před údržbou:** `4bca66f8c7980eb3352a5833294e97515e835dec` (`main` @ `0.30.0`, zachována)  
**Základ Maintenance II (`main` po sloučení Maintenance I):** `3a8d6007e3e4d9d3f1bba4595c6e9869296e38f7`  
**Větev Maintenance II:** `maintenance/ii-context-safety-tests` (připravena k review a schválení před sloučením do `main`)

---

## 1. Stav nálezů určených pro Maintenance II

| Část | Položka | Stav | Hlavní commity na větvi |
|---|---|---|---|
| **II-A** | Zachování referenčního commitu `4bca66f` a zamrazení T1–T4 ([work/maintenance-benchmarks.md](maintenance-benchmarks.md)) | **Hotovo** | `e120270`, `69f436f` |
| **II-A (A12)** | Úplná izolace `tools/upload_probe.gd` od `user://` (config, fronta, legacy token, symlinky/junctions, falešný úspěch, `_exit_tree()`) + izolovaný regresní test v dětském procesu | **Hotovo (po 2 kolech Codex review)** | `8f98119`, `ca26bb2` |
| **II-B** | Zštíhlení `AGENTS.md`, `CLAUDE.md` (`@AGENTS.md`), `work/ai-workflow.md`; vytvoření `ARCHITECTURE.md`, `work/INDEX.md`, `docs/dev/{testing,android-perf,release-and-hygiene}.md`; aktualizace `work/world-state.md` | **Hotovo (po Codex review)** | `00f989a`, `69f436f` |
| **II-B** | Ověření 4 AI klientů v Relay worktree + analýza dvojité injekce `AGENTS.md` v Antigravity | **Hotovo** | sekce 3 níže |
| **II-B** | A/B měření instrukcí a referenční měření T1/T2 v neslučovaných worktree | **Hotovo** | sekce 4 níže |
| **II-C** | `tests/run.ps1`: `.uid`/`.import` první → UTF-8 BOM check (`.ps1` vyjmuty) → ověření `dest_files` a jednorázový `--import` (90 s timeout) → strukturovaný souhrn selhání | **Hotovo (po Codex review)** | `4ae2408`, `ca26bb2` |
| **II-C** | Vyvážené rozdělení `tests/advanced_play_test.gd` na 4 tematické sady nad `tests/play_suite_base.gd` + deterministický `_music_loader` | **Hotovo (5/5 zelených běhů)** | `4ae2408`, `ca26bb2`, finální fix `_music_loader` |

---

## 2. Srovnání velikosti instrukcí před a po (II-B)

*Poznámka: velikosti souborů v bajtech nejsou přímým počtem tokenů ani úsporou kvót; reálné tokeny závisí na tokenizéru a prompt cachingu jednotlivých klientů.*

| Soubor | Před (`4bca66f`) | Po (Maintenance II-B) | Změna |
|---|---:|---:|---:|
| `AGENTS.md` | 13 406 B (13,1 KiB, 95 L) | **6 795 B (6,6 KiB, 71 L)** | **−49,3 %** (0 ztráta tvrdých pravidel) |
| `CLAUDE.md` | 3 157 B (3,1 KiB, 28 L) | **524 B (0,5 KiB, 11 L)** | **−83,4 %** (`@AGENTS.md` + Claude/Relay delta) |
| `work/ai-workflow.md` | 17 998 B (17,6 KiB, 63 L) | **12 786 B (12,5 KiB, 107 L)** | **−29,0 %** (zachovány všechny role, pravidla a vzorec tempa) |
| **Součet povinných instrukcí** | **34 561 B (33,8 KiB)** | **20 105 B (19,6 KiB)** | **−41,8 %** |
| `work/world-state.md` | 4 243 B (4,1 KiB, 38 L) | 5 097 B (5,0 KiB, 53 L) | Aktualizováno z v22 → `VERSION := 40`, doplněna API |
| `ARCHITECTURE.md` (nový) | — | 7 622 B (7,4 KiB, 67 L) | Ruční mapa 9 subsystémů, `main.gd`, invariantů a pravidla průběžné aktualizace |
| `work/INDEX.md` (nový) | — | 3 869 B (3,8 KiB, 47 L) | Roztřídění všech 218 souborů ve `work/` do 4 skupin |
| `docs/dev/testing.md` (nový) | — | 4 977 B (4,9 KiB, 64 L) | Profily (vč. 4 play sad), `TestSupport`, simulace, LOD testy |
| `docs/dev/android-perf.md` (nový) | — | 3 321 B (3,2 KiB, 47 L) | Family Link (`-KeepInstalled`, `-Device`), Tailscale, P95 |
| `docs/dev/release-and-hygiene.md` (nový) | — | 4 770 B (4,7 KiB, 46 L) | 4 období/LOD checklist, `CHANGELOG.md`/vydání, úklid temp/worktree |

---

## 3. Ověření AI klientů a příčina dvojité injekce v Antigravity

Všechny čtyři dostupné klienty jsme ověřili v **čerstvých Relay worktree vláknech** (`worktree: true` nad novými instrukcemi `00f989a`) bez jediného čtení souborů nástroji — čistě z automaticky načteného kontextu, včetně 5 kontrolních otázek (spouštěč `work/ai-workflow.md`, `-KeepInstalled`/`-Device`, P95 limity A7/Moto G73, spouštěče `docs/dev/release-and-hygiene.md` a `ARCHITECTURE.md`):

| Klient (přes Relay) | Automaticky načtené instrukce | Kopie projektového `AGENTS.md` | 5 kontrolních otázek (bez čtení souborů) | Poznámka |
|---|---|---:|---:|---|
| **Claude Code** (`63891017`, Haiku Medium) | `CLAUDE.md` + automaticky rozbalené **`@AGENTS.md`** | **1** (worktree) | **5 / 5** | `@AGENTS.md` funguje čistě bez extra `Read` volání a bez duplikace |
| **Codex** (`aff450b7`, Terra 6.1 Medium) | `AGENTS.md` (worktree); `CLAUDE.md` nenačten | **1** (worktree) | **5 / 5** | CWD = worktree |
| **OpenCode** (`4ab3e529`, DeepSeek V4.1 Flash High) | projektové `AGENTS.md` (worktree) + globální `~/.config/opencode/AGENTS.md`; `CLAUDE.md` nenačten | **1** (+ 1 globální) | **5 / 5** | CWD = worktree |
| **Antigravity — nové `worktree: true`** (`b43d1817`, Hydrogen Medium) | `AGENTS.md` z worktree (`Active Workspaces` = jen worktree) | **1** (worktree) | **5 / 5** | CWD = worktree; **žádná dvojitá injekce** |
| **Antigravity — po `move_to_worktree`** (`880f2cfb`, toto vlákno) | `AGENTS.md` z `C:\Users\drad\git\vlacky` **i** z worktree | **2** (main + worktree) | **5 / 5** | `Active Workspaces` ponechává oba adresáře a `Command Working Directory` zůstává `git\vlacky` |

- **Prokázaná příčina dvojité injekce v Antigravity:** Nastává specificky při použití `mcp_relay_move_to_worktree` u vlákna zahájeného v hlavním checkoutu. Relay při přesunu připojí worktree do `Active Workspaces`, aniž by odebral původní hlavní checkout (a ponechá `Command Working Directory` na hlavním checkoutu). Antigravity načítá `AGENTS.md` pro každý aktivní workspace a deduplikuje pravidla jen podle cesty souboru (`agy-customizations/SKILL.md:96-98`), takže vloží obě kopie. Nové vlákno spuštěné přímo přes `start_threads(..., worktree: true)` má jen 1 workspace a 1 kopii `AGENTS.md`.
- **Doporučení mimo repozitář Vláčků (samostatný úkol pro Relay / Antigravity, nic neměněno):** v Relay při `move_to_worktree` pro Antigravity ACP nahradit seznam `Active Workspaces` výhradně novým worktree a přepnout `Command Working Directory` na worktree (shodně s `start_threads(worktree: true)`). Do té doby zkrácení `AGENTS.md` na 6,6 KiB snižuje dopad na polovinu i u přesunutých vláken.
- **Nedostupné k ověření:** samostatné spuštění klientů mimo Relay (Cursor/Muse/Amp nejsou nainstalované či přihlášené).

---

## 4. Výsledky A/B měření instrukcí a referenčních běhů T1/T2

Všechny 4 běhy proběhly na **Claude Haiku 5.5 High** v izolovaných **neslučovaných** worktree nad **totožným produkčním kódem `0.30.0` a totožným původním `tests/run.ps1`** (čistý A/B test instrukcí Maintenance II-B oproti `4bca66f`).

| Běh | Výchozí stav | Výsledek testu | Doba běhu (orientačně) | Kvalita / pozorování |
|---|---|---|---|---|
| **T1 – PŘED** (`9e77b80f`, commit `70715b9`) | `4bca66f` (staré instrukce) | PASS (`building`, 972 kontrol, 23 s) | ~14 min | 1 nechtěná změna mimo rozsah (`CHANGELOG.md`), 1 kompilační iterace, narazil na chybějící `.godot/imported` |
| **T1 – PO II-B** (`fc5d086c`, commit `9a05da7`) | `00f989a` (nové instrukce II-B) | PASS (`building`, 974 kontrol, ~24 s) | **~5m 47s** | 0 nechtěných souborů (`CHANGELOG.md` správně ponechal vedoucímu), 0 kompilačních chyb; narazil na stejný starý `run.ps1` import trap |
| **T2 – PŘED** (`585a1dc2`, commit `2db2960`) | `4bca66f` (staré instrukce) | PASS (`Saving`, 324 kontrol) | ~5m 50s | První běh `Saving` vypršel na 60 s timeout bez `--import` |
| **T2 – PO II-B** (`0b9dff51`, commit `02f88ee`) | `00f989a` (nové instrukce II-B) | PASS (`Saving`, 325 kontrol) | ~7m 10s *(běžel souběžně se 3 vlákny)* | Čistý výsledek bez nechtěných souborů; rovněž narazil na 60 s timeout starého `run.ps1` bez `--import` |

- **Dostupná telemetrie a omezení:**
  - Přesné vstupní, výstupní a cachované tokeny jednotlivých vláken jsou přes **Relay MCP nedostupné** (nejsou vystavené v `find_threads` ani `read_thread`).
  - Celková spotřeba kvót (`usage_limits`) za **celou Maintenance II** (A12 + opravy, II-B, 4 klienti, 4 A/B běhy T1/T2, II-C + opravy, 2 kola Codex review): **Claude Pro `0 % → 4 %` weekly** (`37 %` 5h session), **Codex `76 % → 77 %` weekly** (+1 p.b.), **OpenCode Go `77 % → 77 %` monthly** (< 1 p.b.), **Antigravity nedostupné**.
  - Všech 4 ze 4 běhů na starém `tests/run.ps1` ztratilo čas timeoutem v čerstvém worktree bez `--import` — což přímo potvrdilo praktickou hodnotu Maintenance II-C.
  - Běhy T3 a T4 jsou zmrazené v [work/maintenance-benchmarks.md](maintenance-benchmarks.md) a ponechány pro vyhodnocení Maintenance V dle potřeby.

---

## 5. Výsledky testů `Quick`, `Play` a `Full` (II-C)

Srovnání za shodných podmínek: **Windows, Godot 4.7.2 console, headless, 3 workery (`-Jobs 3`), zahřátá cache, sekvenční běh bez souběžných vláken**.

| Profil | Před (`4bca66f`) | Po (`ca26bb2` + `_music_loader` fix) | Změna |
|---|---|---|---|
| **Full** | 11 sad, **6 059 kontrol**, 0 selhání, **110,80 s** (`advanced_play` 110,75 s) | 14 sad, **6 082 kontrol** (+23 z A12), 0 selhání, **81,81 s** | **−29,0 s (−26,2 %)**, v cílovém pásmu 75–85 s |
| **Play** | 1 sada (`advanced_play`), **2 973 kontrol**, **110,75 s** | 4 sady, **2 996 kontrol** (+23 z A12), 0 selhání, **47,29 s** | **−63,5 s (−57,3 %)** |
| **Quick** | 5 sad, **1 692 kontrol**, 0 selhání, **26,64 s** | 5 sad, **1 692 kontrol**, 0 selhání, **26,45 s** | Beze změny pokrytí i rychlosti |

**Rozpis 4 rozdělených play sad (v závěrečném `Full` / `Play`):**
- `play_traffic_test.gd`: 1 035 kontrol (37,65 s / 36,91 s)
- `play_roads_test.gd`: 323 kontrol (36,14 s / 35,40 s)
- `play_world_test.gd`: 938 kontrol (24,72 s / 23,45 s)
- `advanced_play_test.gd`: 700 kontrol (23,94 s / 23,68 s; v `Quick` `--smoke` 92 kontrol / 4,21 s); další 2 po sobě jdoucí stabilitní běhy `advanced_play` prošly čistě (22,98 s a 23,06 s).
- **Nové ochrany v `tests/run.ps1` (ověřené živě):** chybějící `.uid` selže před importem; BOM v `.json` odmítnut (`.ps1` vyjmuty kvůli PowerShellu 5.1); při prázdné/neúplné `.godot/imported/` (90 chybějících `dest_files`) proběhne jednou `--import` (timeout 90 s, ANSI stripping, kontrola chyb i následné úplnosti); při selhání vypíše deduplikovaný souhrn `(chyba + at:)` s názvem scénáře.

---

## 6. Výsledek izolace upload sondy (`A12`)

- `tools/upload_probe.gd` před `add_child(uploader)` nastavuje `config_path`, `queue_directory`, `legacy_credentials_path` a `use_environment = false` výhradně do nově vytvořené dočasné složky (`DirAccess.create_temp` / neexistující složka v `OS.get_cache_dir()`).
- `is_probe_folder()` a `has_link_in_path()` normalizují cestu, vyžadují absolutní cestu bez `.`/`..`, odmítají `user://`, `res://` i jejich globalizované cesty (case-insensitive) a odmítají symlinky/junctions v jakémkoli nadřazeném segmentu i koncové složce; `_remove_tree()` do symlinků/junctions nevstupuje; `_exit_tree()` po `wait_idle()` uklízí i při předčasném zavření scény; `ok = true` vyžaduje potvrzené odeslání (ne prázdnou frontu při `available() == false`).
- Regresní pokrytí v `tests/advanced_play_test.gd` (`_upload_probe` + `_upload_probe_profile` přes samostatný proces `tests/upload_probe_child.gd` s `use_custom_user_dir=true` a JSON výstupem) ověřuje s umělými daty a mock transportem, že falešný `user://` profil (`upload.cfg`, `upload.json`, `world.json`, `upload_queue/`) zůstává bitově nedotčen a nic z herní fronty se neodešle.

---

## 7. Výsledky nezávislého review (Codex Sol 6.2 Medium)

1. **Kolo 1 — bezpečnostní review A12 (`abcaa4f7` na `43e6910`):** 0× P1, 3× P2 (kontrola cesty/symlinků, falešný úspěch bez odeslání, izolace regresního testu v dětském procesu) a 2× P3 (`_exit_tree()` úklid, zpřísnění asercí). Vše opraveno v `c0e8569`.
2. **Kolo 2 — celkové review Maintenance II (`11fa413c` na `c0e8569`, `00f989a`, `1eec588`):** **0× P1**, 4× P2 (kontrola symlinků i v nadřazených segmentech cesty v `upload_probe.gd`, JSON výstup v `upload_probe_child.gd` odolný vůči mezerám + `game_files == 1`, vrácení výslovného souhlasu se změnou verze a krátkého plánu před větší změnou vzhledu/pravidel do `AGENTS.md`/`work/ai-workflow.md`, deterministický `_music_loader`) a 2× P3 (zpřesnění popisu DTO vs. prostředí/UI v `ARCHITECTURE.md`/`work/world-state.md`, vylepšení `Get-MissingImportCache`/ANSI/deduplikace v `tests/run.ps1`). Vše zapracováno (`69f436f`, `ca26bb2`).
3. **Doplňková lokální oprava vedoucím (výjimka bodu 1 `work/ai-workflow.md`):** finální běh `Play` odhalil v `_music_loader` (`tests/advanced_play_test.gd:1757, 1775`) chybějící dokončení přechodu před `set_playlist("summer")` a neodebraný požadavek v `sound._requests` před testem `real = Main.Soundscape.new()`. Příčina byla ověřena přímo v `soundscape.gd`, úprava byla 5 řádků čistě v testu (bez změny produkčního kódu) a ověřena 4 po sobě jdoucími čistými průchody (`Play`, 2× `advanced_play`, `Full`).

---

## 8. Otevřené problémy, omezení měření a připravenost na Maintenance III-A

- **Otevřené a neověřené body:**
  - `tools/upload_probe.gd` nebyla spuštěna na fyzickém Android zařízení přes `tools/android.ps1 -UploadProbe` (neodesíláme na produkční endpoint bez pokynu). Pokud má `%TEMP%` symlink v nadřazené cestě (např. `/var` na macOS), `has_link_in_path` bezpečně odmítne spuštění bez zásahu do `user://`.
  - Junction testy v `_upload_probe` běží na Windows (přes `mklink /J`); mimo Windows se přeskočí.
  - Per-thread tokenová telemetrie zůstává přes Relay MCP nedostupná; hodnocení úspory v Maintenance V bude potřeba opřít o nativní CLI logy (kde existují) a opakované páry se stejnými úlohami.
  - 63 existujících worktrees a 80 lokálních větví (vč. dočasných benchmark větví T1/T2) zůstává nedotčeno jako samostatný úklidový úkol.
- **Připravenost na Maintenance III-A:** **Připraveno po schválení a sloučení Maintenance II do `main`.** Bezpečnostní riziko A12 je uzavřené, instrukce i `ARCHITECTURE.md` jsou ověřené na 4 klientech, `tests/run.ps1` chrání metadata/BOM/čerstvý import a `Full` běží o 26 % rychleji (~81,8 s) se strukturovanou diagnostikou selhání.
