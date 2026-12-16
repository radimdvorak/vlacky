# Measurement and audit tools

Reproduction tools from Maintenance VIII-A and VIII-D are in `tools/audit/` as small standalone scripts in Python 3 (standard library only; verified on Python 3.12). They are run from the repository root with `python tools/audit/<nástroj>.py` (on Windows `py` also works). All except `queue_model.py` take `--rev <sha>` (default `HEAD`): they read files via `git show` / `git ls-tree`, check nothing out and do not change the working tree; `--repo <cesta>` allows a different clone and `--json` gives machine-readable output. `queue_model.py` accepts `--rev` for reading the given repo-relative JSON via `git show`.

| Tool | What it measures | Example |
|---|---|---|
| `static_audit.py` | file sizes (lines = number of LF + 1 only without a trailing LF, bytes, number of functions), largest files and functions (range from `func` to the next `func` at the same or lower indentation), chains `world._a._b` on code without comments and strings, production vs tests | `python tools/audit/static_audit.py --rev 6057a3e` |
| `context_metrics.py` | bytes of the mandatory AI context: lead = `AGENTS.md` + `CLAUDE.md` + `work/ai-workflow.md`; worker `--cut old` (same methodology as VIII-A: §2 items 7–8, all of §3.7, the core of §3.8) or `--cut new` (new VIII-B scope: §2 items 7–8, §3.7 Task brief/Base revision/Isolation, the intro of §3.8, Practical conclusions for both worker and lead, §3.9 `message_lead`); every line including LF; reads both the Czech (historical revisions) and the English workflow, detects the language from the labels in §3.7 and §3.8 and fails with an error instead of reporting a partial number when labels are mixed, unrecognized or incomplete (the Czech old cut tolerates labels missing in early revisions) | `python tools/audit/context_metrics.py --rev 1e397f7d --cut old` → 31,723 / 10,065 B; `--rev e5f4eb2b --cut new` → 22,847 / 11,034 B |
| `dependency_graph.py` | edges `preload("…gd")` and `load("…gd")` over `scripts/` and `tests/` (comments and calls written inside strings, including triple-quoted ones, are not counted; target `res://` or relative), cycles = SCCs with more than one node, self-loops separately, fan-in/out | `python tools/audit/dependency_graph.py --rev 6057a3e` |
| `private_overreach.py` | `world._*` in `scripts/` and `tests/` (occurrences/files) and generic `._*` in `scripts/` (occurrences/calls/files) on code without comments and strings | `python tools/audit/private_overreach.py --rev 6057a3e` |
| `queue_model.py` | model of the test-suite queue: makespan for `--jobs` (default 3,4) in the original order and in LPT (descending by measured length, stable order on ties; the next suite goes to the earliest free worker, on a tie to the lower index); the given `LaunchOrder` must contain every measured suite exactly once, otherwise it ends with an error | `python tools/audit/queue_model.py --results work/benchmarks/maintenance-viii-a-testing-2026-12-15.json --profile Full --jobs 3,4` |

## Queue model inputs

`queue_model.py` reads `results.json` with suite lengths:

- output of `tests/run.ps1` (root `Suites` with `Name`/`Seconds`, optionally `Order`/`LaunchOrder`),
- output of `tools/measure-test-profiles.ps1` (root `Runs`; selection `--run <Label>`),
- test JSON `work/benchmarks/maintenance-viii-a-testing-*.json` (root `profiles`; selection `--profile <název>`).

The model is a pure assignment simulation without CPU contention and without the overhead of starting new suites; suite times are measured inputs. With `--rev <sha>`, the given repo-relative JSON is read via `git show` (the file must therefore be saved at that revision).

## Reproduction against reference revisions

| Metric | Documented | Tool | Result |
|---|---|---|---|
| Static audit 6057a3e | `scripts/` 174 files, ~77,000 lines; `main.gd` 7,680 L / 340 functions; 0 preload cycles; `world._*` 1,136/48 + 2,180/36; chains 70 / production 3 | `static_audit.py`, `private_overreach.py`, `dependency_graph.py` | 174 files, 77,080 lines, `main.gd` 7,680 L / 340 f; 0 cycles; 1,136/48 + 2,180/36; generic `._*` 1,593/235/69; chains 70 / production 3 (`playground.gd:173`, `sky_explorer.gd:368`, `:454`) |
| Dependency edges 6057a3e | 863 unique `preload`, 867 incl. `load`, self-load `animal_model.gd:119` | `dependency_graph.py` | 863 / 867, 927 literals, 0 cycles, self-load `load` at `scripts/view3d/animal_model.gd:119`; 6 literals (2 targets: `tools/upload_probe.gd`, `experiments/view3d/perf_fixes.gd`) outside `scripts/`+`tests/` are listed by the tool as `unresolved` and not counted |
| AI context before VIII-B (1e397f7d, old cuts) | lead 31,723 B; worker 10,065 B | `context_metrics.py --cut old` | 31,723 B (7,734 + 524 + 23,465); 10,065 B (7,734 + 374 + 1,434 + 523) |
| AI context after VIII-B with the Muse addendum (e5f4eb2b, new cuts) | lead 22,847 B; worker ~11,034 B | `context_metrics.py --cut new` | 22,847 B (7,910 + 594 + 14,343); 11,034 B (7,910 + 321 + 1,055 + 427 + 1,206 + 115) |
| AI context at the VIII-E E3 measurement (before the VIII-B2 translation) | documented 22,847 / 11,034 at VIII-B | `context_metrics.py --cut new` | 23,042 B / 11,229 B; the +195 B difference is only in `AGENTS.md` (8,105 vs 7,910 B) after the VIII-D edit of the line about `Astronomy`/`Performance`; `work/ai-workflow.md` is identical at 14,343 B |
| Queue model Full (A3 testing JSON) | @3: 130.72 s original / 124.76 s LPT; @4: 116.22 s / 95.43 s; measured 130.8 s | `queue_model.py --profile Full --jobs 3,4` | @3: 130.720 / 124.760 s (−4.56 %); @4: 116.220 / 95.430 s (−17.89 %); measured wall 130.800 s |
| Queue model phase 3 (new LPT revision, `new-lpt-full-j3-r1.json`) | measured 397.5 s @3 | `queue_model.py --run new-lpt-full-j3` | model @3: 396.914 s original / 396.571 s LPT; @4 (from the same lengths): 300.500 / 300.715 s |

Note on accuracy: the old scripts from `%TEMP%` used a simple lexer that handled only double quotes, and some targets outside `scripts/`+`tests/` were silently skipped. The new lexer handles single and triple-quoted strings too (on 6057a3e it gives the same numbers) and lists unresolved targets; historical data is not changed.

## Check manifest

Comparison of check manifests is already covered by `tools/test-manifest.ps1` (`-Merge`, `-Before`/`-After`, label normalization, fixtures and profiles); the procedure and tests are in [testing.md](testing.md#check-manifest-fixtures-and-group-timings). The tool is not duplicated here.

## Tool tests

`python tools/audit/test_audit_tools.py` — 17 offline tests (lexer without comments/strings, counts and chains of private accesses, counts/ranges of functions, acyclic graph, calls inside strings, two-node cycle, self-load and comment, unresolved target, manual LPT example, queue input formats, `LaunchOrder` check, old/new context cuts and a small git fixture verifying reading via `--rev` without checkout). In CI both Python test packages (`tools/audit/`, `tools/agent-metrics/`) run as the job `Python nástroje (Ubuntu)` in `tests.yml`, thus also before a release; a documentation-only push to `main` skips them along with the other tests.
