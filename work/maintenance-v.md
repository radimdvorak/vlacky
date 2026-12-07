# Závěrečné vyhodnocení údržbového okénka (Maintenance I–V)

- **Datum:** 2026-12-07
- **Referenční revize před údržbou:** `4bca66f8c7980eb3352a5833294e97515e835dec` (`main` @ vydání `0.30.0`, zachována)
- **Výsledná revize po Maintenance IV:** `f567aadc5417e033dbe946570c039f6403dec91b` (`main`, zelené CI `Testy` i `Noční simulace`)
- **Větev vyhodnocení:** `maintenance/v-verification` (pouze vyhodnocení a aktualizace dokumentace; bez změn produkčního kódu, bez nového vydání)
- **Nezávislé posouzení metodiky a závěrů:** Claude Sonnet 5.5 Medium (`ece47333`, 2× P1, 5× P2, 7× P3 — všechny nálezy zapracovány níže)
- **Navazující zprávy:** [Maintenance I – audit](maintenance-audit.md) · [Maintenance II](maintenance-ii.md) · [Maintenance III-A](maintenance-iii-a.md) · [Maintenance III-B](maintenance-iii-b.md) · [Maintenance IV](maintenance-iv.md) · [Protokol T1–T4](maintenance-benchmarks.md)

---

## 1. Souhrnná tabulka metrik před a po (V-A)

Všechna čísla jsou skutečně naměřená za srovnatelných podmínek (Windows PC, Godot 4.7.2 console/GUI, 3 workery, zahřátá cache); odhady jsou vždy výslovně označeny.

| Oblast / metrika | Před (`4bca66f`, `0.30.0`) | Po (`f567aad`, po M-IV) | Změna / hodnocení |
|---|---:|---:|---|
| `AGENTS.md` | 13 406 B (70 L) | **6 795 B (47 L)** | **−49,3 %** (0 ztráta tvrdých pravidel) |
| `CLAUDE.md` | 3 157 B (17 L) | **524 B (7 L)** | **−83,4 %** (`@AGENTS.md` + delta) |
| `work/ai-workflow.md` | 17 998 B (52 L) | **12 786 B (80 L)** | **−29,0 %** |
| **Součet povinných instrukcí AI** | **34 561 B** | **20 105 B** | **−41,8 %** *(bajty ≠ tokeny; tokeny viz sekce 3)* |
| Navigační dokumentace (`ARCHITECTURE.md`, `work/INDEX.md`, `docs/dev/*`) | 0 souborů (0 B) | **5 souborů (28 221 B)** | Cílené načítání dle úkolu místo skenování 100+ souborů |
| Automatické načítání klienty (Relay `worktree: true`) | Neověřeno; dvojitá injekce v Antigravity | **Ověřeno na 4 klientech (5/5 otázek)** | 1 kopie `AGENTS.md` v novém worktree; příčina dvojité kopie po `move_to_worktree` lokalizována v Relay |
| Přístupy `world._*` v `scripts/` | 1 114 (46 souborů) | **1 054 (47 souborů)** | −60 přístupů |
| Privátní přesahy mezi subsystémy (`world._a._b`) | 90 | **6** | **−93,3 %** (veřejné kontrakty na vlastnících dat) |
| Typované `var world: Node2D` v `scripts/` | 0 / 26 | **10 / 26** | UI, overlaye a `view_mode.gd` |
| Preload cykly (SCC v `scripts/` + `tests/`) | 2 (1 v `scripts/`, 1 v `tests/`) | **0** (203 souborů) | **−100 %** (`world_scale.gd`, `boat_wake.gd`, `boat_test_support.gd`) |
| Globální mutable `static var` přepínače v `scripts/view3d/` | 18 | **0** | Izolované instanční `RenderOptions` (`"gameplay"` vs. `"tablet"`) |
| Přidání ukládaného + vratného pole entity | 5 míst ve 2 velkých souborech (`world_store.gd` + `history_state.gd`) | **1 malý modul `scripts/entity_state.gd`** | Ověřeno živě v benchmarku `T2-B1` (0 zásahů do `world_store.gd` / `history_state.gd`) |
| Aktivní `.gd` skripty (`scripts` / `tests` / `tools` / `experiments` / `addons`) | 138 / 53 / 39 / 42 / 1 (**celkem 273**) | **144 / 59 / 16 / 36 / 1 (celkem 256 aktivních)** | +29 archivovaných sond v `archive/historical-probes/` (pod `.gdignore`); HLOD v1 odstraněn (−240/+44 ř.) |
| Profil `Quick` (lokálně, 3 workery) | 5 sad, 1 692 kontrol, 26,64 s | **5 sad, 1 788 kontrol, 25,42 s** | +96 kontrol, **−4,6 %** času |
| Profil `Play` (lokálně, 3 workery) | 1 sada, 2 973 kontrol, 110,75 s | **4 sady, 3 015 kontrol, 46,68 s** | +42 kontrol, **−57,9 %** času (−64,1 s) |
| Profil `Full` (lokálně, 3 workery) | 11 sad, 6 059 kontrol, 110,80 s | **14 sad, 6 211 kontrol, 80,49 s** | +152 kontrol, **−27,4 %** času (−30,3 s) |
| Profil `Story` (lokálně) | 1 sada, 190 kontrol, 23,02 s | **1 sada, 190 kontrol, 22,42 s** | Beze změny (−0,6 s) |
| Import v čerstvém worktree (`tests/run.ps1`) | Všech 11 sad viselo do timeoutu (210 s) | **Automatický `--import` + kontrola `.uid`/BOM** | **Regrese zavedená v okénku (Windows):** ve 2 ze 3 čerstvých worktree proces `--import` dopsal všech 180 souborů, ale neukončil se do 90 s (zdržení 15–30 min; viz sekce 7) |
| Simulace a replay determinismus | `Village` 101 `car_stalled`, `Village` 2026 + `view_switch` `replay_divergence`, noční `seed 202612071` `redo_state`, exit leak `4 ObjectDB` + `RailFeature._sound` | **Vše PASS, 0 selhání, 0 úniků v `Play` a `Village`** | `Village` 234 327/0, `building` 707/0 na GH Actions, `windows-smoke` 0 úniků |
| CI `Testy` (`Hra (Godot, Windows)`) | 192 s (`Full` 153 s, bez cache) | **162 s studený / 131 s teplý** (`Full` 116 s / 90 s) | Obhajitelné zrychlení z II-C cca **−30 až −40 s** (šum runneru ~26 s na témže commitu); Godot cache šetří ~0 s, zvyšuje odolnost |
| Bezpečnost a závislosti | `upload_probe.gd` sahala do `user://`; `upload-worker` 4 high zranitelnosti | **`upload_probe.gd` plně izolována; `upload-worker` 0 zranitelností** | Ověřeno regresními testy + `npm audit --audit-level=low` |

---

## 2. Prokázané přínosy — a dvě zjištěné regrese okénka

### Prokázané přínosy
1. **Rychlejší zahřáté lokální i CI testy:** `Full` klesl z 110,8 s na **80,5 s (−27,4 %)** a `Play` z 110,8 s na **46,7 s (−57,9 %)** při vyšším počtu kontrol (+152 v `Full`); v CI klesl krok `Testy (Full)` ze 153 s na 90–116 s (obhajitelný přínos ~30–40 s).
2. **Skutečné architektonické zjednodušení bez riskantního přepisu monolitů:** zavedení `scripts/entity_state.gd`, `RenderOptions` a veřejných kontraktů zredukovalo privátní přesahy mezi subsystémy z 90 na 6 (−93 %) a odstranilo oba preload cykly i 18 globálních mutable přepínačů. V úloze `T2-B1` agent bez nápovědy v zadání našel `entity_state.gd` přes `ARCHITECTURE.md` a vůbec nemusel zasahovat do `world_store.gd` ani `history_state.gd`.
3. **Spolehlivější testy, simulace a bezpečnost:** odstraněn ojedinělý CI únik OGG audia při ukončení (`4 ObjectDB`), opraven reálný únik `AudioStreamPlayer` v `RailFeature`, vyřešeny chyby v simulacích (`Village` 101, `Village` 2026, `view_switch`, `±π` rotace v `building_simulation_test.gd`, `--forest-only`), izolována `tools/upload_probe.gd` (A12) a opraveny 4 high zranitelnosti v `server/upload-worker`.
4. **Snížení spotřeby tokenů v souladu s cílem na T1/T2:** v měřených bězích klesly celkové vstupní i výstupní tokeny a počet volání nástrojů o ~20–34 % (viz omezení vzorku v sekci 3).

### Dvě regrese odhalené při závěrečném ověření (zařazené do `PLAN.md` k opravě)
1. **Windows `--import` shutdown hang v `tests/run.ps1` (zavedeno v II-C):** ve 2 ze 3 čerstvých worktree při V-B (`T2-B1`, `T1-B2`) proces `Godot --headless --import` zapsal všech 180 souborů do `.godot/imported`, ale sám se neukončil do 90 s; runner jej vyhodnotil jako selhání a agenti strávili 15–30 minut ručním obejitím. Na čerstvém Windows worktree tak wall-clock doba v praxi **regredovala** (`T2` 268,5 s → 1 756,2 s; `T1-B2` 1 941,4 s).
2. **Studená přestavba 3D geometrie velkého světa (+63,7 ms / +11,9 %, zavedeno v III-B–IV):** fázová sonda na `large-generated-world.json` potvrdila nárůst z 534,4 ms na 598,1 ms (hlavně `scenery_terrain` +55,8 ms; hlavní hypotéza viz sekce 4.2).

---

## 3. Efektivita AI agentů — výsledky V-B (T1–T4)

### 3.1 Dostupnost nativních per-thread tokenových metrik
Prověřeno bez čtení přihlašovacích údajů a nesouvisejících projektů (filtrováno výhradně na worktree/adresáře `vlacky` z 2026-12-07):
- **Claude Code (`~/.claude/projects/<worktree>/*.jsonl`):** **dostupné přesné per-call metriky** (`input_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens`, `output_tokens`, `thinking_tokens`, `tool_use`). *Metodická korekce:* každý blok odpovědi (`thinking`/`text`/`tool_use`) v JSONL opakuje finální `usage` stejného `message.id`, proto jsou hodnoty deduplikovány podle `message.id` (bez deduplikace by součty byly ~3× nadhodnocené).
- **Codex (`~/.codex/sessions/2026/12/07/*.jsonl`):** **dostupné přesné per-session metriky** (`total_token_usage`).
- **OpenCode (`~/.local/share/opencode/opencode.db`, tabulka `session_v2`):** **dostupné přesné per-session metriky** (`tokens_input`, `tokens_cache_write`, `tokens_cache_read`, `tokens_output`, `tokens_reasoning`).
- **Antigravity (`transcript.jsonl`):** **dostupné přesné per-turn metriky** (`input_tokens`, `cache_read_tokens`, `output_tokens`).
- **Relay MCP (`find_threads` / `read_thread`):** tokeny nevystavuje; vyhodnocení stojí výhradně na nativních záznamech klientů.

### 3.2 Výsledky referenčních úloh T1–T2 (Claude Haiku 5.5 High, izolované neslučované worktree)

*Metodická poznámka:* `start_threads(worktree: true)` v Relay vždy větví z `main` (`f567aad`). Abychom neměnili `main` ani nemíchali spouštění přes Relay s přímým CLI mimo Relay, jsou výchozí běhy **A (`4bca66f`)** převzaty ze shodného Relay prostředí a téhož modelu Claude Haiku 5.5 High z baseline měření Maintenance II (kdy `main` byl na `4bca66f`) spolu s mezikrokem **II-B** (jen instrukce nad `4bca66f`) a porovnány s čerstvými sekvenčními běhy **B (`f567aad`)** na stejném PC (`T1-B1`, `T2-B1`, `T1-B2`). Doby `Wall-clock` v tabulce pocházejí jednotně z časových razítek první a poslední události v JSONL (proto se liší od orientačních dob včetně režie Relay v `work/maintenance-ii.md`: `775,1 s` vs. `~14 min`, `268,5 s` vs. `~5m 50s`).

| Běh | Revize (stav) | API volání | Tool calls | Upravené soubory | Wall-clock (JSONL) | `input` | `cache_create` | `cache_read` | **Celkem vstup** | **`output`** *(thinking)* | Výsledek a pozorování |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| **T1-A** (`9e77b80f`, `70715b9`) | `4bca66f` (před) | 37 | 49 | 3 *(+nechtěný `CHANGELOG.md`)* | 775,1 s | 74 | 133 528 | 4 268 629 | **4 402 231** | **49 848** *(35 433)* | PASS (`972/0`), 1 kompilační chyba, pád na chybějící import cache |
| *T1-II-B* (`fc5d086c`, `9a05da7`) | `00f989a` (jen instrukce) | 27 | 38 | 2 | 318,0 s | 54 | 107 835 | 2 596 214 | 2 704 103 | 39 652 *(27 570)* | PASS (`974/0`), 0 chyb, stále starý `run.ps1` |
| **T1-B1** (`a9529c9b`, `9008b1f`) | `f567aad` (po M-IV) | **27** | **38** | 3 *(vědomý `CHANGELOG.md`)* | **231,0 s** | 54 | 121 220 | 2 399 263 | **2 520 537** | **34 943** *(23 178)* | **PASS (`975/0`)**, auto-import OK, ověřen selhávající test před opravou |
| **T1-B2** (`b7c6d25c`, `9e44ec2`) | `f567aad` (po M-IV) | **30** | **36** | **2** | **1 941,4 s** *(regrese `--import`)* | 60 | 115 287 | 3 254 831 | **3 370 178** | **30 589** *(21 612)* | **PASS (`974/0`)**, ověřen selhávající test; ~30 min zdržení na Windows `--import` shutdown hangu |
| **T1 průměr B (`n=2`) vs A (`n=1`)** | `4bca66f → f567aad` | **−23,0 %** | **−24,5 %** | — | **+40,1 %** *(231 / 1 941 s)* | — | **−11,4 %** | **−33,8 %** | **−33,1 %** | **−34,3 %** | Tokeny nižší i při hangu; wall-clock silně poškozen Windows `--import` hangem |
| **T2-A** (`585a1dc2`, `2db2960`) | `4bca66f` (před) | 29 | 46 | 4 (`lamp`, `world_store`, `history_state`, `test`) | 268,5 s | 58 | 104 767 | 2 693 064 | **2 797 889** | **34 764** *(21 788)* | PASS (`324/0`), timeout 60 s na chybějící `--import` |
| *T2-II-B* (`0b9dff51`, `02f88ee`) | `00f989a` (jen instrukce) | 36 | 49 | 4 | 373,2 s | 72 | 118 097 | 3 939 151 | 4 057 320 | 35 971 *(22 397)* | PASS (`325/0`), souběžný běh se 3 vlákny, starý `run.ps1`, bez `entity_state.gd` (+45 % vstupu proti T2-A) |
| **T2-B1** (`e01d2143`, `5a2967b`) | `f567aad` (po M-IV) | **25** | **32** | **3** (`lamp`, **`entity_state`**, `test`) | **1 756,2 s** *(regrese `--import`)* | 50 | **86 728** | **2 147 027** | **2 233 805** | **26 462** *(15 210)* | **PASS (`404/0`)**, sám našel `entity_state.gd` přes `ARCHITECTURE.md`; >23 min zdržení na Windows `--import` hangu |
| **T2 B1 vs A (`n=1`)** | `4bca66f → f567aad` | **−13,8 %** | **−30,4 %** | **−1 soubor** | **+554 %** *(1 756 s vs 269 s)* | — | **−17,2 %** | **−20,3 %** | **−20,2 %** | **−23,9 %** | 0 zásahů do `world_store.gd` a `history_state.gd` |

- **Poctivé vyhodnocení experimentálního cíle 20–30 % úspory tokenů:**
  - Prostý průměr relativních změn obou úloh je **−26,7 % celkových vstupních tokenů / −29,1 % výstupních tokenů** (vážený součet tokenů napříč oběma úlohami −28,1 % / −30,0 %; počet tool calls −27,4 %).
  - **Cíl 20–30 % ale nelze při tomto vzorku označit za statisticky potvrzený:** výsledky jsou **v souladu s úsporou kolem 20–30 %**, avšak rozptyl samotných běhů je srovnatelný s efektem (`T1-B1` 2,52 M vs `T1-B2` 3,37 M = rozdíl 34 % na totožné revizi; `T2-II-B` vyšel o +45 % hůře než `T2-A`; `T1-II-B` s pouhými instrukcemi byl lepší než průměr B: 2,70 M vs 2,95 M). Navíc výchozí běhy A mají `n=1` z dřívější relace (jiný stav serverové prompt cache a vliv chybějícího importu v původním `run.ps1`) a **~97 % „celkového vstupu“ tvoří `cache_read`**, takže reálný dopad na kvótu předplatného je menší než prosté procento celkového vstupu (více rozhodují `cache_create` −11 až −17 % a `output` −24 až −34 %).
- **T3 a T4 (odchylky od původního protokolu):**
  - **T3 (`"bench"` feature):** neprovedeno jako párové A/B měření. Omezení spočívalo specificky v Relay `start_threads(worktree: true)`, které vždy větví z `main` (`f567aad`); ruční `git worktree add <cesta> 4bca66f` by sice `main` nepřepnul, ale vyžadoval by spuštění mimo Relay (jiný harness a system prompt než u B běhů).
  - **T4 (`Village` seed 101):** původní chyba `car_stalled` byla opravena v Maintenance IV-B2 (`f48788b`). Nezmrazení náhradní chyby je **vědomou odchylkou od protokolu `work/maintenance-benchmarks.md:55`**, protože v `main` nebyla nalezena srovnatelná otevřená reprodukovatelná chyba dopravy se stejným rozsahem.

---

## 4. Testy, CI cache, simulace a výkonová měření (V-C, V-D)

### 4.1 CI na `main` a přínos Godot cache (skutečné běhy na GitHub Actions)

| Běh GitHub Actions | Stav / revize | Celkový čas `Hra (Godot, Windows)` | Krok Godot (cache + příprava + post) | `Testy (Full)` / simulace | Poznámka |
|---|---|---:|---:|---:|---|
| `47709505583` (`Testy`, `0.30.0`, bez cache) | PASS (`4bca66f`) | 192 s | 5 s (přímé stažení) | 153 s | Před rozdělením `advanced_play_test.gd` |
| `47814527788` (`Testy`, po III-B, bez cache) | PASS (`7fa4150`) | 156 s | 6 s (přímé stažení) | 116 s | Efekt II-C rozdělení testů (−37 s) |
| `47847660107` pokus 1 (`Testy`, **studený cache miss**) | PASS (`f567aad`) | 162 s | **15 s** (1 s miss + 6 s download/SHA-512 + 8 s uložení ~79 MB) | 116 s | `Upload worker`: 22 s |
| `47847660107` pokus 2 (`Testy`, **teplý cache hit**) | PASS (`f567aad`) | **131 s** | **8 s** (4 s obnova z cache + 4 s ověření obou `.exe` + 0 s post) | 90 s | `GODOT_CACHE_HIT: true`; `Upload worker`: 25 s |
| `47848285309` (`Noční simulace`, `building`, **teplý hit**) | PASS (`f567aad`) | 126 s | **7 s** (4 s obnova + 3 s příprava + 0 s post) | `Self-test` 28/0 (4 s), `202612071,731,2026,42` **707/0** (71 s) | Oprava `±π` ověřena živě v nočním workflow |

- **Objektivní závěr k CI a Godot cache:** na GitHub-hosted Windows runnerech trvá přímé stažení z GitHub Releases jen 5–7 s, zatímco teplé obnovení ~79 MB zstd cache + kontrola obou binárek zabere **7–8 s** (studený běh s uložením 15 s). **Časová úspora samotné cache je tedy ~0 s**; jejím skutečným přínosem je **odolnost proti dočasným výpadkům či rate-limitům GitHub Releases** napříč `tests.yml` a všemi 3 joby `nightly.yml` při zachování SHA-512 ověření. Na témže commitu `f567aad` kolísal krok `Testy (Full)` mezi 116 s a 90 s (šum runneru ~26 s), takže obhajitelné zrychlení CI díky rozdělení testů v II-C je zhruba **−30 až −40 s** (nikoli plný rozdíl 192 → 131 s).

### 4.2 Finální relativní PC výkon (V-C): `4bca66f` (A) vs `f567aad` (B)
**Metodika:** RTX 4060 Laptop GPU, Windows, 1280×720, Godot 4.7.2 GUI, reálný herní renderer (`--gameplay-smoke --uncapped`, `model_lod_enabled = true`, `game_ui = true`), tiché sekvenční běhy bez souběžné zátěže, vyvážené střídavé pořadí **`A1 → B1 → B2 → A2`** (12 scén v každém běhu = 24 A vs 24 B na každý profil; ověřená ujetá vzdálenost vozidel `tr` 975–2 754, `car` 1 227–17 506).

| Profil (12 scén/běh, ABBA) | A1 (`4bca66f`) | A2 (`4bca66f`) | **A průměr** | B1 (`f567aad`) | B2 (`f567aad`) | **B průměr** | **Delta B vs A** |
|---|---:|---:|---:|---:|---:|---:|---:|
| **`regular` — avg P95 (ms)** | 7,19 | 8,43 | **7,81** | 7,42 | 8,11 | **7,77** | **−0,04 ms (−0,5 %)** |
| `regular` — avg CPU update (ms) | 3,95 | 4,57 | **4,26** | 4,12 | 4,45 | **4,29** | +0,03 ms (+0,7 %) |
| `regular` — medián `geometry_build_ms` | 295,8 | 311,6 | **303,7** | 301,7 | 316,8 | **309,3** | +5,6 ms (+1,8 %) |
| **`stress` (5 vlaků, 32 aut) — avg P95 (ms)** | 13,72 | 13,68 | **13,70** | 13,47 | 13,85 | **13,66** | **−0,04 ms (−0,3 %)** |
| `stress` — avg CPU update (ms) | 9,28 | 9,28 | **9,28** | 9,21 | 9,31 | **9,26** | −0,02 ms (−0,2 %) |
| `stress` — medián `geometry_build_ms` | 337,4 | 336,3 | **336,9** | 347,7 | 342,6 | **345,2** | +8,3 ms (+2,5 %) |
| **Velký generovaný svět (`large-generated-world.json`) — avg P95 (ms)** | 3,61 | 4,01 | **3,81** | 4,16 | 4,11 | **4,14** | **+0,33 ms (+8,7 %)** *(oba B nad oběma A)* |
| Velký generovaný svět — avg CPU update (ms) | 0,86 | 0,98 | **0,92** | 0,98 | 0,99 | **0,99** | +0,07 ms *(teplé A2 0,98 vs B 0,98–0,99)* |
| **Velký generovaný svět — medián `geometry_build_ms`** | 626,4 | 692,2 | **659,3** | 743,2 | 748,5 | **745,9** | **+86,6 ms (+13,1 %; +54 ms teplé)** |

- **Interpretace plynulosti snímků:**
  - Na **`regular` (−0,5 %) a `stress` (−0,3 %)** není mezi `4bca66f` a `f567aad` žádná zjistitelná regrese plynulosti. Drift `+14–18 %` z IV-E (měřený na jiné dvojici revizí `7fa4150`/`ebe265d`, kde ABBA ovlivnil výkyv v `B2 = 9,66 ms`) se neopakoval; rozptyl samotného `regular` mezi `A1` (7,19 ms) a `A2` (8,43 ms) činí **+17 %**, takže šum nelineárního zahřívání notebooku je srovnatelný s dřívějším výkyvem.
  - Na **velkém generovaném světě** jsou oba běhy B o něco pomalejší než oba běhy A (`+0,33 ms`, `+8,7 %` na velmi rychlých ~4ms snímcích; při srovnání zahřátých běhů `A2 4,01` vs `B1/B2 4,16/4,11` jde o `+0,10–0,15 ms`).
- **Prokázaná regrese studené přestavby 3D geometrie a hlavní hypotéza (fázová sonda ABBA, 5× `rebuild(state, true)` na `large-generated-world.json`):**
  - Celkový čas studené přestavby vzrostl z **A = 534,4 ms** (`A1 537,8`, `A2 530,9`) na **B = 598,1 ms** (`B1 589,9`, `B2 606,2`) → **+63,7 ms (+11,9 %)**. (Závěr IV-E, že šlo pouze o šum, tedy platil jen pro `regular`, nikoli pro velký svět s velkým počtem lesních a polních buněk.)
  - Rozpad fází: téměř všechny ostatní fáze (`read`, `configure`, `rails`, `roads_stations`, `infrastructure`, `merge`, `sync`) jsou shodné na 0,1 ms; hlavní nárůst leží ve **`scenery_terrain`: 335,4 ms → 391,2 ms (+55,8 ms, +16,6 %)**, menší příspěvek mají `scenery` (+3,5 ms) a `scenery_meadow` (+3,0 ms).
  - **Hlavní hypotéza příčiny (zatím neověřena měřením opravy):** v `scripts/view3d/scenery.gd` volá metoda `_options()` dynamický lookup `view.get("options")` uvnitř smyček fáze `_terrain()` (`_terrain`, `_field_row`, `_inner_forest`, `_add_trunk`, `_batch_chunk`) i fáze `_meadow()` (`_meadow`, `_wash`). Mezi `4bca66f` a `f567aad` se ale `scenery.gd` měnil i v dalších commitech (`de4bee4`, `f533372`, `48f0a25`), takže přesný podíl `view.get("options")` potvrdí až A/B změření cílené opravy. (Obdobné `_options()` v `scripts/view3d/model_lod.gd` neleží přímo v `_terrain()`, ale stojí za sjednocení spolu se `scenery.gd`.)
  - **Navržený postup v `PLAN.md`:** uložit typovanou referenci `_opts: RenderOptions` jednou na začátku `Scenery.build()` (a analogicky v `ModelLOD`) a přeměřit účinek stejným fázovým ABBA testem.

### 4.3 Fyzická zařízení (V-D)
- **Moto G73 5G (`100.80.203.28:34393`, revize `7fa4150` — tedy před změnami IV-B až IV-D, `-KeepInstalled`):** v rámci IV-F proběhly 3 reálné herní běhy nad jedním sdíleným APK ([work/benchmarks/3d-gameplay-moto-g73-2026-12-07.json](benchmarks/3d-gameplay-moto-g73-2026-12-07.json), ověřené ujeté vzdálenosti):
  - `regular/gameplay`: **6 / 7** celkových režimů ≤ 33,3 ms; **`cab` 33,9 ms** (+0,6 ms; první měřicí úsek kabiny dosáhl **42,0 ms**).
  - `stress/gameplay`: **5 / 7** celkových režimů ≤ 33,3 ms; **`cab` 35,8 ms** (první úsek **50,5 ms**), **`driver` 33,5 ms**; u `driver_fog` (celkově 32,3 ms) měl jeden úsek **39,9 ms**.
  - `regular/gameplay_forest`: **6 / 6** režimů ≤ 33,3 ms (21,3–22,7 ms).
- **Neověřeno / otevřeno před příštím vydáním *(stav ke dni V-D; Galaxy Tab A7 následně A/B ověřen v sekci 10.3)*:** Galaxy Tab A7 (cíl P95 ≤ 40 ms), párové A/B měření Moto G73 `4bca66f` vs `f567aad` (telefon nebyl v době V-D dostupný) a zbývající řádky matice z `work/maintenance-iv.md` (sekce 8.2). **Mobilní výkon jako celek není tímto okénkem uzavřen jako ověřený.**

---

## 5. Celková dostupná spotřeba kvót a tokenů za údržbové okénko

### 5.1 Nativní tokenová telemetrie ze záloh lokálních klientů — **dolní odhad (filtr `vlacky`, pouze 2026-12-07)**
*Omezení:* tabulka zachycuje relace z 2026-12-07 (Maintenance II–V); nezahrnuje úvodní část Maintenance I z pozdního večera 2026-12-06 (`3a8d600`) ani 3–4 pomocné workery Antigravity `gemini-4-hydrogen` v samostatných složkách `brain/`.

| Role / klient | Relace / tahy | Vstupní (necach.) | `cache_write` | `cache_read` | Výstupní *(thinking / reasoning)* | Rozsah v tabulce |
|---|---:|---:|---:|---:|---:|---|
| **Vedoucí:** Antigravity (`gemini-4-neon`, High) | 1 hlavní vlákno (423 tahů) | 2 675 145 | *neevidováno zvlášť* | 114 022 524 | 494 711 | Hlavní vlákno vedoucího (bez samostatných Hydrogen workerů) |
| **Pracovníci + review:** Claude Code (Haiku 5.5 High + Sonnet 5.5 Med) | 19 relací (858 API volání) | 1 675 | 2 710 294 | 114 684 329 | 1 114 442 *(649 496)* | M-II & M-V T1/T2 benchmarky, Moto G73, IV-B2 doprava, review Sonnet |
| **Nezávislá review:** Codex (`gpt-6.2-sol`, Medium) | 6 relací | 503 147 *(6 843 371 vč. cache)* | 0 | 6 340 224 | 38 674 *(6 529)* | Review M-II (2 kola), M-III-A, M-III-B, M-IV a související 2026-12-07 relace |
| **Pracovníci:** OpenCode Go (`deepseek-v4.1-flash`, High + Max) | 5 relací (4× High, 1× Max) | 698 511 | 10 318 | 59 995 904 | 94 603 *(152 075)* | Testy, CI cache, `upload-worker`, archivace, III-B2 `entity_state.gd`, 3 opravy IV |

### 5.2 Stav a delta kvót (`usage_limits`) za celé údržbové okénko
- **Codex (ChatGPT Plus):** `76 % → 92 %` týdenního limitu (**+16 p.b.**; reset za 3 d 3 h).
- **Claude Pro:** `0 % → 11 %` týdenního limitu (**+11 p.b.**; 5h okno se v 17:50 resetovalo, aktuálně 1 %).
- **OpenCode Go:** `77 % → 78 %` měsíčního limitu (**+1 p.b.**; týdenní 0 %, 5h 0 %).
- **Antigravity (Google AI Pro):** `usage_limits` hodnotu nevystavuje (**neznámá kvóta**).
- **Placené API kredity / Extra Usage:** **0** (vše běželo výhradně v rámci aktivních předplatných).

---

## 6. Přínosy, které nelze snadno kvantifikovat

- **Čitelná mapa systému (`ARCHITECTURE.md`, `work/INDEX.md`, `docs/dev/*`):** snižuje kognitivní zátěž pro člověka i čerstvé agenty; eliminuje hledání pravidel ve 218 starých souborech ve `work/`.
- **Bezpečnější oddělení pohledu a simulace:** odstranění 18 globálních mutable přepínačů (`RenderOptions`) a oddělení `"gameplay"` od historického `"tablet"` zabraňuje tichým chybám v benchmarcích a testech; rozpojení preload cyklů brání nečekaným cyklickým chybám při načítání tříd.
- **Důvěryhodnost signálu z testů a nočních simulací:** odstranění 5 reálných zdrojů falešných pádů a tichých úniků (`_music_loader`, OGG exit leak, `RailFeature._sound`, `view_switch`/`save_reload` wall-time, `±π` rotace) znamená, že budoucí červené CI bude signalizovat skutečnou regresi, ne šum harnessu.
- **Zdrženlivost u monolitů:** vědomé rozhodnutí nedělit preventivně `main.gd`, `road_traffic.gd`, `world_view.gd` a `infrastructure.gd` ušetřilo velký rizikový refaktoring bez prokázaného přínosu a zachovalo stabilitu hry.

---

## 7. Neověřené oblasti a zbývající technický dluh

1. **Windows shutdown hang `Godot --headless --import` v `tests/run.ps1` (regrese z II-C, vysoká priorita) *(později vyřešeno recovery cestou v sekci 10.1, `0b52785`/`60d2e9b`)*:** ve 2 ze 3 čerstvých worktree během V-B dopsal `--import` všech 180 souborů do `.godot/imported/`, ale neukončil se do 90 s (zdržení 15–30 min na agenta). Doporučená oprava: při dosažení timeoutu (nebo po zapsání `[ DONE ] loading_editor_layout` + 0 chybějících `dest_files` a 0 chyb v logu) ukončit proces a přijmout kompletní cache.
2. **Regrese studené přestavby 3D na velkém světě (`+63,7 ms` / `+11,9 %`, z III-B–IV) *(později odstraněno přímým `_opts` v sekci 10.1, `00abb1e`/`282edc4`)*:** ověřit hlavní hypotézu (`view.get("options")` v `scenery.gd` a sjednocení s `model_lod.gd`) uložením `_opts` a fázovým ABBA přeměřením.
3. **Fyzická mobilní zařízení (V-D, před příštím vydáním) *(Galaxy Tab A7 následně A/B ověřen v sekci 10.3; Moto G73 A/B a zbytek matice zůstávají otevřené)*:** zbývá změřit Galaxy Tab A7 (P95 ≤ 40 ms) a párové A/B na Moto G73 (`4bca66f` vs `f567aad`, včetně sledování prvních úseků `cab` 42–50,5 ms a `driver_fog` 39,9 ms).
4. **Předexistující exit warning `world_input` *(později vyřešeno v sekci 10.1, `df7e031`)*:** v `Full` vypisuje `world_input` 3 `ObjectDB` instance (`Node2D` + `AudioStreamPlayer` + `AudioStreamPlayerInternal`) a 1 `CanvasItem` RID (předexistující před Maintenance IV).
5. **Dvojitá injekce `AGENTS.md` po `move_to_worktree` v Antigravity:** příčina leží v Relay ACP, nikoli v repozitáři Vláčků; nová vlákna `start_threads(..., worktree: true)` ji nemají.
6. **Úklid ~65+ historických lokálních větví a neslučovaných worktrees** (vč. benchmark větví T1/T2): záměrně ponecháno beze změny; řešit až na výslovný pokyn uživatele.
7. **Ostatní odložené body:** P3 herní rozhodnutí z `PLAN.md` (kroky postaviček v historii Zpět/Znovu v `scripts/produce_takers.gd`) a major přechod `vitest` 5.x v `server/upload-worker` (zaznamenáno v `work/maintenance-iv.md`; 0 otevřených zranitelností).

---

## 8. Doporučený dlouhodobý režim průběžné údržby

1. **Pravidlo chlapce-skauta místo velkých údržbových oken:** `main.gd`, `road_traffic.gd`, `world_view.gd` a `infrastructure.gd` refaktorovat **výhradně cíleně** při konkrétní změně funkcionality nebo opravě prokázané chyby.
2. **Udržovat `ARCHITECTURE.md` a `work/INDEX.md` průběžně** ve stejném commitu, který mění hranice subsystémů, `WorldStore.VERSION` nebo přidává významný modul.
3. **Každé nové sdílené ukládané pole** přidávat do `scripts/entity_state.gd` spolu s paritním testem (starý save, validace, reload, Zpět/Znovu).
4. **Hlídat regresní hygienu jednou za vydání:** zkontrolovat `npm audit` v `server/upload-worker`, noční simulace (`Noční simulace`), 0 preload cyklů a stav `PLAN.md` (hotové body ihned mazat).
5. **Při jakékoli změně 3D výkonu nebo přestavby** měřit výhradně vyváženými střídavými páry (`A1→B1→B2→A2`) na tichém stroji a oddělovat šum teplotního zahřívání notebooku od reálných regresí.

---

## 9. Doporučení k návratu k vývoji herní funkcionality

Údržbové okénko splnilo hlavní cíle (rychlejší zahřáté testy a stabilní CI/simulace, čistší hranice subsystémů, uzavřená bezpečnostní rizika a tokenová spotřeba v souladu s cílem na T1/T2), přičemž závěrečné ověření zároveň včas zachytilo dvě konkrétní malé regrese. Doporučené pořadí dalších kroků:

1. **Dvě rychlé opravy zjištěných regresí (před dalším vývojem):**
   - Ošetřit Windows `--import` shutdown hang v `tests/run.ps1` (odstraní 15–30min zdržení čerstvých worktrees).
   - Otestovat a aplikovat uložení `_opts: RenderOptions` v `scripts/view3d/scenery.gd` (a `model_lod.gd`) s fázovým ABBA ověřením na velkém světě (`scenery_terrain`).
2. **Hraní s dítětem a mobilní měření před příštím vydáním:** dokončit otevřenou matici na Galaxy Tab A7 a Moto G73 (zvlášť `cab` na Moto G73 a nové prvky z `PLAN.md` bod 1).
3. **Návrat k herní funkcionalitě dle `PLAN.md`:** pokračovat v malých hratelných krocích s jasným přínosem pro dítě — nejblíže jsou **břehy vody** (malebnost), **Etapa H** (mřížka pro koleje), nebo **nákladní auto s bednami**.

---

## 10. Dodatek: Závěrečné opravy regresí (`maintenance/final-regression-fixes`)

Na větvi `maintenance/final-regression-fixes` (nad `db73f87`) byly cíleně vyřešeny obě regrese zachycené v Maintenance V i předexistující exit warning v `world_input_test.gd` (bez změny historických měření výše):

### 10.1 Přehled commitů a výsledků
1. **Windows `--import` shutdown hang (`0b52785` + review fix `60d2e9b` — `tests/godot-import.ps1`, `tests/run.ps1`, `tests/test-godot-import.ps1`, `docs/dev/testing.md`):**
   - Intermitentní shutdown hang Godotu 4.7.2 po dokončení `[ DONE ] reimport` a `[ DONE ] loading_editor_layout` (reprodukováno v 1 ze 6 čerstvých worktrees, bez dětského procesu) je ošetřen jednorázovou recovery cestou bez opakování importu.
   - Při timeoutu 90 s zastaví výhradně vlastní procesový strom runneru (`taskkill /T /F /PID` chráněný proti stderr pod `$ErrorActionPreference = 'Stop'` + záložní `Stop-Process` s ověřením času vzniku procesu proti znovupoužití PID; nikdy nevybírá podle jména `Godot*`).
   - Přijetí vyžaduje současně: dokončenou fázi `loading_editor_layout` bez otevřených fází, 0 chyb v logu, `Get-MissingImportCache == 0`, stabilní fingerprint cache a zastavený strom.
   - **Ověření:** `tests/test-godot-import.ps1` **18/18 assertions PASS** (všech 6+2 případů: normální import, reálný shutdown hang s dětským procesem, neúplné fáze `truncated`, předem ukončené PID `2c`, neúplná cache, chyba v logu, teplá cache, chybějící `.uid`/`.import`) + **6 reálných čerstvých worktrees** (vč. simulovaného 90s shutdown hangu i finálního čerstvého worktree na `60d2e9b`: auto-import + `building` **970/0 za 20,84 s**).
2. **Regrese studené přestavby velké 3D krajiny (`00abb1e` + `282edc4` — `scripts/view3d/scenery.gd`, `tests/view_test.gd`):**
   - Hypotéza `view.get("options")` se potvrdila: typovaná instanční cache `_opts: RenderOptions` obnovovaná v `Scenery.build()` a přímé čtení `_opts` v horkých smyčkách zcela odstranily regresi při zachování instanční izolace (`tests/view_test.gd` `_render_options_checks` nově ověřuje výměnu `view.options` i izolaci druhého pohledu). `model_lod.gd` byl záměrně ponechán beze změny (není v cestě `scenery_terrain` a testy spoléhají na živé čtení bez přestavby).
   - **Vyvážená 6běhová fázová ABBA sonda** (`A1→B1→Base1→B2→A2→Base2`, tiché PC, `large-generated-world.json`, 10 studených přestaveb na revizi, `model_lod_enabled = true`):

| Revize | `COLD` průměr (ms) | `scenery_terrain` (ms) | `scenery_meadow` (ms) | `scenery` (ms) | Delta vs `4bca66f` |
|---|---:|---:|---:|---:|---:|
| `4bca66f` (`0.30.0`, baseline) | **543,9** | **341,2** | 86,8 | 84,7 | výchozí |
| `db73f87` (před opravou `_opts`) | 573,7 | 375,1 | 85,8 | 81,9 | +29,8 ms (+5,5 %) |
| **`282edc4` (přímé `_opts`)** | **539,4** | **340,6** | 86,3 | 82,3 | **−4,5 ms (−0,8 %; −34,3 ms vs `db73f87`)** |

   - Reprezentativní uncapped PC kontrola na `282edc4`: `regular` avg P95 **7,42 ms** (CPU 4,14 ms, medián `geometry_build_ms` **298,6 ms**); `stress` `baseline_overview` P95 **14,11 ms** (medián `geometry_build_ms` 348,4 ms; v pozdějším úseku `baseline_close` nastal tepelný/systémový výkyv 19,89 ms po 5 min souvislé uncapped zátěže).
3. **Předexistující exit warning v `world_input_test.gd` (`df7e031` — `tests/christmas_checks.gd`):**
   - Nepřipojený `Train.new()` mimo strom uvolňuje explicitně `_wait_indicator` a `_horn` před `train.free()`. `world_input_test.gd --verbose`: **257/0, 0 ObjectDB úniků, 0 RID úniků**.

### 10.2 Závěrečné ověření a nezávislé review
- **Nezávislé review (Claude Sonnet 5.5 Medium, `7cf3cea4`):** **0× P1, 1× P2** (`taskkill` stderr pod `$ErrorActionPreference = 'Stop'` v `tests/godot-import.ps1:221`), několik P3 (ochrana PID podle `CreationDate`/`StartTime`, úklid tagu v testu). Vše zapracováno v `60d2e9b` + ověřeno novým testem `PASS 2c`.
- **Plné testy a čistota (`60d2e9b`):** `Full` **6 212 kontrol, 0 selhání (80,18 s)**; `view` **1 142/0**; `experiment-3d -Test` **153/0**; grafické 3D rendery `--forest-only --forest-renders` **79/0** (51 PNG snímků s `model_lod_enabled = true`); preload cykly **0** napříč 203 `.gd` soubory; čerstvý worktree auto-import + `building` **970/0 (20,84 s)**.
- **Otevřené neověřené oblasti (nezměněno):** mobilní měření na Moto G73 (párové A/B proti `4bca66f`) a zbývající řádky matice (2D dlouhé tahy na Moto G73, velký generovaný 3D svět na zařízeních, přestavba po úpravě na A7) zůstávají otevřenou podmínkou před příštím vydáním; samotný interní bug Godotu 4.7.2 při ukončování `--import` je spolehlivě ošetřen recovery cestou; úklid starých lokálních větví/worktrees, P3 kroky postaviček v Zpět/Znovu a `vitest` 5.x zůstávají odložené.

### 10.3 Živé A/B měření na Galaxy Tab A7 (`SM-T500`, `R9TR30LB53J`, 2026-12-07)
- **Podmínky:** porovnání `4bca66f8c7980eb3352a5833294e97515e835dec` (`0.30.0`, baseline) vs `4f20c08929e1ab6e0a76be3dc6eb33f89c1c92be` (`main` po údržbě); `cz.vlacky.hra.benchmark` ponechán nainstalovaný (`-KeepInstalled` u všech 5 běhů, `-ReuseInstalled` bez opakované instalace u sdíleného APK, běžná hra ani `world.json` nedotčené), AC napájení, baterie 67–68 %, teplota 23,0 → 27,5 °C, ověřená ujetá vzdálenost všech vozidel (`train_distance_world` 1 550–11 875 m, `car_distance_world` 5 973–76 275 m). Kompletní neupravená data: [work/benchmarks/3d-gameplay-tab-a7-2026-12-07.json](benchmarks/3d-gameplay-tab-a7-2026-12-07.json).
- **`regular/gameplay` A/B (`4bca66f` vs `4f20c08`, cíl P95 ≤ 40,0 ms):** **7 / 7 režimů pod 40,0 ms na obou revizích**, `guard = 0`, rozdíly −0,85 až +0,10 ms (v šumu jednoho běhu — **0 regrese**):
  - `map`: `23,04 → 22,19 ms` (`−0,85`), `parking`: `26,69 → 26,52 ms`, `depot`: `28,07 → 28,16 ms`, `near`: `35,14 → 34,56 ms` (`−0,58`), `cab`: `31,27 → 31,29 ms`, `driver`: `26,88 → 26,98 ms`, `driver_fog`: `33,91 → 33,93 ms`.
- **`stress/gameplay` A/B (`4bca66f` vs `4f20c08`, 5 vlaků + 32 aut):**
  - `map`: `34,68 → 35,05 ms` (≤ 40 ms); zbývajících 6 případů překračuje 40 ms **již na výchozí revizi `4bca66f`** (`parking` 42,78 → 42,87, `depot` 42,40 → 44,45, `near` 45,57 → 45,49, `cab` 47,63 → 46,77, `driver` 51,74 → 47,67, `driver_fog` 43,76 → 43,84 ms; CPU update 28,8–30,8 ms, `guard` level 2). **Nejde o regresi údržby, ale existující CPU limit `stress` na A7.**
- **`regular/gameplay_forest` (`4f20c08`, ověření HLOD v2 po odstranění HLOD v1):** **6 / 6 režimů bezpečně pod 40,0 ms** (`map` 18,48–18,60 ms, `overview` 25,25–25,43 ms, `guard = 0`).
- **Omezení:** jde pouze o 1 běh na konfiguraci — menší rozdíly (u `regular` do ~0,85 ms, u `stress/driver` ±4 ms při zahřátém běhu 5) leží v šumu a nepředstavují prokázané zrychlení ani zpomalení. Na Moto G73 zbývá párové A/B proti `4bca66f` (cíl P95 ≤ 33,3 ms) a zbývající scénáře matice z `work/maintenance-iv.md` jako samostatná ověřovací aktivita před vydáním.
