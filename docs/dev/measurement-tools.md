# Měřicí a auditní nástroje

Reprodukční nástroje z Maintenance VIII-A a VIII-D jsou v `tools/audit/` jako malé samostatné skripty v Pythonu 3 (jen standardní knihovna; ověřeno na Pythonu 3.12). Spouští se z kořene repozitáře příkazem `python tools/audit/<nástroj>.py` (na Windows funguje i `py`). Všechny kromě `queue_model.py` mají `--rev <sha>` (výchozí `HEAD`): čtou soubory přes `git show` / `git ls-tree`, nic necheckoutují a nemění pracovní strom; `--repo <cesta>` umožní jiný klon a `--json` dá strojový výstup. `queue_model.py` přijímá `--rev` pro čtení zadaného repo-relativního JSON přes `git show`.

| Nástroj | Co měří | Příklad |
|---|---|---|
| `static_audit.py` | velikosti souborů (řádky = počet LF + 1 jen bez koncového LF, bajty, počet funkcí), největší soubory a funkce (rozsah od `func` do dalšího `func` na stejné či menší odsazení), řetězy `world._a._b` na kódu bez komentářů a řetězců, produkce vs testy | `python tools/audit/static_audit.py --rev 6057a3e` |
| `context_metrics.py` | bajty povinného AI kontextu: vedoucí = `AGENTS.md` + `CLAUDE.md` + `work/ai-workflow.md`; pracovník `--cut old` (stejná metodika jako VIII-A: §2 body 7–8, celý §3.7, jádro §3.8) nebo `--cut new` (nový rozsah VIII-B: §2 body 7–8, §3.7 Zadání/Výchozí revize/Izolace, úvod §3.8, Praktické závěry pro pracovníka i vedoucího, §3.9 `message_lead`); každý řádek vč. LF | `python tools/audit/context_metrics.py --rev 1e397f7d --cut old` → 31 723 / 10 065 B; `--rev e5f4eb2b --cut new` → 22 847 / 11 034 B |
| `dependency_graph.py` | hrany `preload("…gd")` a `load("…gd")` nad `scripts/` a `tests/` (komentáře a volání zapsaná uvnitř řetězců, i trojitých, se nepočítají; cíl `res://` nebo relativní), cykly = SCC s více než jedním uzlem, self-loop zvlášť, fan-in/out | `python tools/audit/dependency_graph.py --rev 6057a3e` |
| `private_overreach.py` | `world._*` v `scripts/` a `tests/` (výskyty/soubory) a generické `._*` v `scripts/` (výskyty/volání/soubory) na kódu bez komentářů a řetězců | `python tools/audit/private_overreach.py --rev 6057a3e` |
| `queue_model.py` | model fronty testovacích sad: makespan pro `--jobs` (výchozí 3,4) v původním pořadí a LPT (sestupně podle naměřené délky, stabilní pořadí při shodě; další sada jde na nejdříve volného workera, při shodě nižší index); uvedené `LaunchOrder` musí obsahovat každou měřenou sadu právě jednou, jinak skončí chybou | `python tools/audit/queue_model.py --results work/benchmarks/maintenance-viii-a-testing-2026-12-15.json --profile Full --jobs 3,4` |

## Vstupy modelu fronty

`queue_model.py` čte `results.json` s délkami sad:

- výstup `tests/run.ps1` (kořen `Suites` s `Name`/`Seconds`, případně `Order`/`LaunchOrder`),
- výstup `tools/measure-test-profiles.ps1` (kořen `Runs`; výběr `--run <Label>`),
- testovací JSON `work/benchmarks/maintenance-viii-a-testing-*.json` (kořen `profiles`; výběr `--profile <název>`).

Model je čistá simulace přiřazení bez soupeření o CPU a bez režie startu nových sad; časy sad jsou vstupy z měření. Při `--rev <sha>` se zadaný repo-relativní JSON čte přes `git show` (soubor tedy musí být v dané revizi uložen).

## Reprodukce proti referenčním revizím

| Metrika | Dokumentováno | Nástroj | Výsledek |
|---|---|---|---|
| Statický audit 6057a3e | `scripts/` 174 souborů, ~77 000 řádků; `main.gd` 7 680 L / 340 funkcí; 0 preload cyklů; `world._*` 1 136/48 + 2 180/36; řetězy 70 / produkce 3 | `static_audit.py`, `private_overreach.py`, `dependency_graph.py` | 174 souborů, 77 080 řádků, `main.gd` 7 680 L / 340 f; 0 cyklů; 1 136/48 + 2 180/36; generické `._*` 1 593/235/69; řetězy 70 / produkce 3 (`playground.gd:173`, `sky_explorer.gd:368`, `:454`) |
| Hrany závislostí 6057a3e | 863 unikátních `preload`, 867 vč. `load`, self-load `animal_model.gd:119` | `dependency_graph.py` | 863 / 867, 927 literálů, 0 cyklů, self-load `load` na `scripts/view3d/animal_model.gd:119`; 6 literálů (2 cíle: `tools/upload_probe.gd`, `experiments/view3d/perf_fixes.gd`) mimo `scripts/`+`tests/` nástroj vypíše jako `unresolved` a nepočítá |
| AI kontext před VIII-B (1e397f7d, staré výřezy) | vedoucí 31 723 B; pracovník 10 065 B | `context_metrics.py --cut old` | 31 723 B (7 734 + 524 + 23 465); 10 065 B (7 734 + 374 + 1 434 + 523) |
| AI kontext po VIII-B s dodatkem Muse (e5f4eb2b, nové výřezy) | vedoucí 22 847 B; pracovník ~11 034 B | `context_metrics.py --cut new` | 22 847 B (7 910 + 594 + 14 343); 11 034 B (7 910 + 321 + 1 055 + 427 + 1 206 + 115) |
| AI kontext na současném HEAD | dokumentováno 22 847 / 11 034 k VIII-B | `context_metrics.py --cut new` | 23 042 B / 11 229 B; rozdíl +195 B je jen `AGENTS.md` (8 105 vs 7 910 B) po VIII-D úpravě řádku o `Astronomy`/`Performance`; `work/ai-workflow.md` je shodný 14 343 B |
| Model fronty Full (A3 testing JSON) | @3: 130,72 s původní / 124,76 s LPT; @4: 116,22 s / 95,43 s; měřeno 130,8 s | `queue_model.py --profile Full --jobs 3,4` | @3: 130,720 / 124,760 s (−4,56 %); @4: 116,220 / 95,430 s (−17,89 %); naměřená zeď 130,800 s |
| Model fronty fáze 3 (nová revize LPT, `new-lpt-full-j3-r1.json`) | naměřeno 397,5 s @3 | `queue_model.py --run new-lpt-full-j3` | model @3: 396,914 s původní / 396,571 s LPT; @4 (ze stejných délek): 300,500 / 300,715 s |

Poznámka k přesnosti: staré skripty z `%TEMP%` používaly jednoduchý lexer jen s dvojitými uvozovkami a některé cíle mimo `scripts/`+`tests/` tiše přeskakovaly. Nový lexer zvládá i jednoduché a trojité řetězce (na 6057a3e dává stejná čísla) a unresolved cíle vypisuje; historická data se nemění.

## Manifest kontrol

Porovnání manifestů kontrol už pokrývá `tools/test-manifest.ps1` (`-Merge`, `-Before`/`-After`, normalizace labelů, fixtury a profily); postup a testy jsou v [testing.md](testing.md#manifest-kontrol-fixtury-a-časy-skupin). Nástroj se sem neduplikuje.

## Testy nástrojů

`python tools/audit/test_audit_tools.py` — 13 offline testů (lexer bez komentářů/řetězců, počty a řetězy privátních přístupů, počty/rozsahy funkcí, acyklický graf, volání uvnitř řetězců, dvouuzlový cyklus, self-load a komentář, unresolved cíl, ruční LPT příklad, formáty vstupů fronty, kontrola `LaunchOrder`, staré/nové výřezy kontextu a malý git fixture ověřující čtení přes `--rev` bez checkoutu). V CI běží oba balíky Python testů (`tools/audit/`, `tools/agent-metrics/`) jako job `Python nástroje (Ubuntu)` v `tests.yml`, tedy i před vydáním; čistě dokumentační push do `main` je přeskočí spolu s ostatními testy.
