# Výsledky Maintenance IV – Nástroje, CI, simulace a měřený výkon

- **Datum:** 2026-12-07
- **Větev:** `maintenance/iv-tooling-performance` (nad `main` @ `7fa4150`, po sloučení Maintenance III-B a zeleném CI `Testy` běh `47814527788`)
- **Stav:** dokončeno, nezávisle zrevidováno (Codex Sol 6.2 Medium, všech 5 nálezů zapracováno), ověřeno plnou sadou `Full`, `Play`, `Story`, průzkumnými simulacemi, `experiment-3d -Test`, `test-android-tools.ps1`, `upload-worker` testy + auditem, PC A/B benchmarky i grafickým Windows release buildem; **čeká na schválení uživatele před sloučením do `main` a zahájením Maintenance V**.
- **Rozhodnutí o Maintenance III-C:** plošné preventivní dělení `road_traffic.gd`, `main.gd`, `world_view.gd` a `infrastructure.gd` bylo rozhodnutím uživatele vynecháno; cílené refaktoringy těchto souborů proběhnou jen při konkrétních změnách funkcionality nebo na základě prokázaného problému. Z původního III-C byla do IV-B2 přesunuta pouze kontrola regresního pokrytí dopravy (audit A5).
- **Formát uložených světů a vydávání:** beze změny (`WorldStore.VERSION := 40`, `.github/workflows/release.yml` nedotčen, bez změny verze či tagu, bez zásahu do `user://world.json`).

---

## 1. Stav etap Maintenance IV (IV-A až IV-F)

| Etapa | Oblast | Commit(y) | Stav | Delegováno |
|---|---|---|---|---|
| **IV-A** | Rozpojení preload cyklu `boat_checks ↔ boat_stream_checks`, oprava RNG nestability kouře, příčina a oprava úniku OGG zvuku při ukončení (`4 ObjectDB / 2 resources`) | `697a5a7`, `96e6615` | Hotovo | `697a5a7`: OpenCode (`deepseek-v4.1-flash`); `96e6615`: vedoucí (diagnostika + izolovaný fix test harnessu) |
| **IV-B1** | Deterministické `view_switch` a `save_reload` v play simulacích (`Village` seed 2026) při zachování asynchronní 3D přípravy a kompatibility starších replayů (`format: 1`/`2`) | `ebe265d`, `7e4f123` | Hotovo | Antigravity (`gemini-4-hydrogen`, High) |
| **IV-B2** | Reprodukce a oprava `Village` seed 101 `car_stalled` (autobus v krátkém slepém pahýlu) + audit regresního pokrytí 11 oprav `road_traffic.gd` od 0.27.0 (doplněn 1 chybějící test) | `f48788b`, `b25b437` | Hotovo | Claude (`claude-sonnet-5-5`, High) |
| **IV-C** | Bezpečná CI cache pro Godot v `tests.yml` a `nightly.yml` (s ověřením SHA-512, bez zásahu do `release.yml`); aktualizace `devDependencies` v `server/upload-worker` (4 high → 0 zranitelností) | `8e9d805`, `559a07f`, `7e4f123` | Hotovo | `8e9d805`, `559a07f`: OpenCode (`deepseek-v4.1-flash`); `7e4f123`: review oprava |
| **IV-D** | Archivace 29 historických sond do `archive/historical-probes/` (`.gdignore`), odstranění zamítnutého HLOD v1 a nepoužitého `BoatModels.wake_hull`, oprava cold `adb` daemon stderr a `adb -s <serial> reconnect` | `f54af4c`, `de4bee4`, `1955f6a`, `7e4f123` | Hotovo | `f54af4c`, `de4bee4`, `1955f6a`: OpenCode / Antigravity; `7e4f123`: review oprava |
| **IV-E** | Kontrolovaná relativní A/B PC 3D měření (`--gameplay-smoke --uncapped` i standardní VSync, `7fa4150` vs `ebe265d`), ověření rozptylu `geometry_build_ms` z III-B | bez spekulativních zásahů | Hotovo | Vedoucí (sekvenční izolované běhy) |
| **IV-F** | Pokus o živé měření na Moto G73 (`100.80.203.28:45911`) + matice měření pro Galaxy Tab A7 a Moto G73 | bez commitu (blokováno spánkem/portem telefonu) | Částečně / připraveno na V | Antigravity (`gemini-4-hydrogen`) + vedoucí |
| **Review + Docs** | Nezávislé review (Codex Sol 6.2 Medium, 4× P2 + 1× P3 opraveny v `7e4f123`) a aktualizace `ARCHITECTURE.md`, `PLAN.md`, `work/INDEX.md`, `work/maintenance-iv.md` | `7e4f123` + doc commit | Hotovo | Review: Codex (`gpt-6.2-sol`, Medium) |

---

## 2. Opravené chyby, reprodukce a příčiny

### 2.1 Únik při ukončení (`4 ObjectDB instances were leaked at exit` / `2 resources still in use at exit`)
- **Reprodukce:** během ověřování grafického `tools/windows-smoke.ps1` se podařilo spolehlivě reprodukovat přesně stejné selhání jako dřívější ojedinělé CI selhání v `advanced_play`. Běh s `--verbose` odhalil přesně 4 uvolňované instance: 1× `AudioStreamOggVorbis`, 1× `OggPacketSequence`, 1× `AudioStreamPlaybackOggVorbis` a 1× `OggPacketSequencePlayback`.
- **Příčina:** při okamžitém `quit()` po `world.queue_free()` vlákno Dummy audio mixeru v Godotu ještě drželo aktivní přehrávání hudebního OGG streamu.
- **Oprava (`96e6615`):** `tests/play_suite_base.gd` a `tools/windows-smoke.ps1` před ukončením zastaví `_soundscape`, vyčistí `player.stream = null` na `AudioStreamPlayer` uzlech, uvolní svět přes `queue_free()`, vyčkají 2 snímky a poté 0,15 s nechají doběhnout audio mixer. `windows-smoke.ps1`, grafická kontrola 2D↔3D+save/reload i celý profil `Play` (3 015 kontrol) končí s **0 úniky**.

### 2.2 Preload cyklus v testech a RNG nestabilita kouře (IV-A, `697a5a7`)
- **Preload cyklus:** `tests/boat_checks.gd ↔ tests/boat_stream_checks.gd` rozpojen vyčleněním společných pomocníků do `tests/boat_test_support.gd` (+ `.uid`). Kontrola všech 203 `.gd` souborů v `scripts/` a `tests/` nyní hlásí **0 cyklů**.
- **RNG flake:** `tests/smoke_variants_checks.gd:231` selhával ve 2 ze 200 náhodných běhů kvůli náhodné velikosti obláčku bez deterministického seedu; zafixováno `seed(42)`.

### 2.3 Determinismus play simulací — `Village` seed 2026 a `view_switch` (IV-B1, `ebe265d` + `7e4f123`)
- **Příčina 1 (`Village` seed 2026, `replay_divergence` krok 12):** chyba byla v harnessu (`tests/play_simulation_test.gd`), ne ve hře. Při `save_reload` se vyměňovaly světy při `Engine.time_scale = 1`, takže skutečný wall-clock čas posouval interní časovače simulace (`_wish_clock`, `_traffic._sim_time` apod.) odlišně mezi původním během a replayem.
- **Příčina 2 (`view_switch` v `tests/simulation/play_gesture.gd`):** během čekání `while world.view_mode.preparing` pouštělo `figure_walks` v každém snímku asynchronní 3D přípravy jednu čekající postavičku bez ohledu na `delta = 0`, takže 10 vs. 11 snímků přípravy měnilo stav simulace.
- **Oprava:** asynchronní 3D příprava v produkčním kódu zůstala beze změny. V harnessu se při čekání na `preparing` pozastavuje zpracování simulačních uzlů (s přesným uložením a obnovou seznamu původně běžících uzlů a předchozího `Engine.time_scale`), při `save_reload` se starý svět zastaví před teardown čekáním na audio. Nové deterministické replaye mají `format: 2` při plném zachování čtení a kompatibility starších replayů `format: 1` (zdokumentováno v `docs/dev/testing.md`).

### 2.4 Doprava — `Village` seed 101 `car_stalled` (IV-B2, `f48788b`)
- **Reprodukce:** potvrzeno proti `7fa4150` na trajektorii ze `5882d65`: autobus dlouhý 58 px vjel do 43px slepého pahýlu silnice zanechaného smazáním kusu cesty za provozu; záď autobusu zůstala v křižovatce a vzájemně se zablokovala s čekajícím autem.
- **Oprava (`scripts/road_traffic.gd`):** sdílený filtr `_exit_ports` + `_stub_holds` (použitý v `_plan`, `_free_exit`, `_exit_arm`) vynechává pro vozidlo slepé pahýly kratší než minimální otočný prostor vozidla, pokud pahýl nekončí autobusovou točnou a existuje jiný volný výjezd. Přidán rozlišující regresní test `_short_stub_bus_deadlock` v `tests/play_traffic_test.gd` a krátký záznam v `CHANGELOG.md` (`## [Nevydáno]`).

### 2.5 Nástroje pro Android (`1955f6a` + `7e4f123`)
- `tools/android-common.ps1` (`Invoke-AdbRetry`, `Format-AdbFailure`) a `tools/experiment-3d-android.ps1` nyní čistě ošetřují studený start `adb` démona (`* daemon not running; starting now ...` na stderr) a opravují USB příkaz z neplatného `adb reconnect <serial>` na `adb -s <serial> reconnect`. Ověřeno +4 novými kontrolami v `tools/test-android-tools.ps1` (**101/101 PASS**).

---

## 3. Regresní pokrytí dopravy — audit A5 (`scripts/road_traffic.gd`, od 0.27.0)

Mapování všech 11 předchozích oprav v `scripts/road_traffic.gd` od vydání `0.27.0` (`9be025e` → `7fa4150`):

| # | Commit | Opravený případ | Stav pokrytí |
|---:|---|---|---|
| 1 | `baa9a67` | Deadlock front v křižovatkách | Pokryto v `play_traffic_test.gd` |
| 2 | `12b3c0f` | Ochrana časného zotavení v křižovatce | Pokryto v `play_traffic_test.gd` |
| 3 | `bd58707` | Odblokování ostrých odbočení v křižovatce | Pokryto v `play_traffic_test.gd` |
| 4 | `a4591a8` | Zachování pravidel zotavení u čáry | Pokryto v `play_traffic_test.gd` |
| 5 | `0e2f516` | Odpojená auta neblokují provoz | Pokryto v `play_traffic_test.gd` |
| 6 | `ba8ced1` | Čelní setkání na tečných a ostrých ramenech | Pokryto v `play_traffic_test.gd` |
| 7 | `f0889e1` | Uvolnění výjezdu autobusové točny | Pokryto v `play_roads_test.gd` / `play_traffic_test.gd` |
| 8 | `a481b25` | Přeložené pahýly silnic a výjezdy z točny | Pokryto v `play_roads_test.gd` / `play_traffic_test.gd` |
| 9 | `7f17c52` | Ochrana kontroly výjezdu proti `null` a novým autům | Pokryto v `play_traffic_test.gd` |
| 10 | `af7d642` | Zablokování autobusů a aut v ostrých dvouramenných zatáčkách | Pokryto v `play_traffic_test.gd` |
| 11 | `a26032a` | Omezení ořezu vzdálené dvouramenné zatáčky na `0,45` délky hrany | **Chybělo → doplněno v `b25b437`** (`_corner_dead_end_traffic` v `tests/play_traffic_test.gd`; rozlišující: bez omezení ořez přeteče 115,6 + 115,6 px na 145,6px hraně a selže) |

---

## 4. Výsledky testů, průzkumných simulací a release buildu

| Kontrola | Revize | Výsledek | Kontroly / detaily |
|---|---|---|---|
| `tests/run.ps1 -Profile Full` (14 sad, 3 workery) | `7e4f123` | **PASS** | **6 211 kontrol, 0 selhání**, **78,98 s** |
| `tests/run.ps1 -Profile Play` (všech 4 sad nad `play_suite_base.gd`) | `96e6615` | **PASS** | **3 015 kontrol, 0 selhání**, 46,57 s, 0 úniků |
| `tests/run.ps1 -Profile Story` | `7e4f123` | **PASS** | **190 kontrol, 0 selhání**, 22,39 s |
| `tools/simulate_building.ps1 -Seeds 731,2026 -Steps 60` + replay `road-middle-join.json` | `7e4f123` | **PASS** | **348 + 9 kontrol, 0 selhání** |
| `tools/simulate_play.ps1 -SelfTest` | `7e4f123` | **PASS** | **2 746 kontrol, 0 selhání** |
| `tools/simulate_play.ps1 -Profile Village -Seeds 101,2026 -Steps 30` | `7e4f123` | **PASS** | **234 327 kontrol, 0 selhání** (viz poznámka o `WARNING: 6 ObjectDB` v sekci 10) |
| `tools/experiment-3d.ps1 -Test` (`experiments/view3d/smoke_test.gd`) | `7e4f123` | **PASS** | **153 kontrol, 0 selhání** |
| `tools/test-android-tools.ps1` | `7e4f123` | **PASS** | **101 kontrol, 0 selhání** |
| `server/upload-worker` (`npm ci`, `npm test`, `npm run typecheck`, `npm audit --audit-level=low`) | `96e6615` | **PASS** | **55/55 testů**, 0 TS chyb, **0 zranitelností** |
| Nepublikovaný Windows release build (`vlacky.exe` + `vlacky.pck`, v0.22.1 v `%TEMP%`) — `tools/windows-smoke.ps1` | `96e6615` | **PASS** | `WINDOWS_SMOKE_OK 0.22.1`, **0 ObjectDB úniků, 0 neuvolněných zdrojů** |
| Grafická kontrola exportu v izolovaném profilu (2D trať+vlak → 3D s `model_lod_enabled = true` + 117 kB PNG → 2D → save/reload) | `96e6615` | **PASS** | `RELEASE_GUI_2D_3D_SAVE_OK tracks=1 trains=1 3d_frames=3`, exit 0, **0 chyb, 0 úniků** |
| Preload cykly (`scripts/` + `tests/`) | `96e6615` | **PASS** | **203 `.gd` souborů, 0 cyklů** |

---

## 5. CI cache Godotu a aktualizace `server/upload-worker` (IV-C)

- **CI cache (`.github/workflows/tests.yml`, `.github/workflows/nightly.yml`):**
  - Přidán SHA-pinovaný `actions/cache@55cc834... # v6.1.0` nad rozbalenou složkou `bin` s přesným klíčem `godot-bin-v1-${{ runner.os }}-${{ runner.arch }}-${{ env.GODOT_VERSION }}-${{ env.GODOT_SHA512 }}` bez volných `restore-keys`.
  - Po zapracování review (`7e4f123`) vyžaduje krok stažení přísnou shodu `steps.godot-cache.outputs.cache-hit == 'true'` **a současně** přítomnost obou binárek (`_win64_console.exe` i `_win64.exe`); při jakékoli nesrovnalosti složku `bin` smaže, stáhne archiv z oficiálního URL a plně ověří jeho SHA-512.
  - `.github/workflows/release.yml` zůstal beze změny.
  - *Stav měření:* syntakticky a logicky ověřeno lokálně i v nezávislém review; reálná úspora času studený vs. teplý běh na GitHub Actions runneru se změří po pushnutí a prvních dvou bězích CI.
- **`server/upload-worker` (`559a07f`):**
  - Aktualizovány pouze kompatibilní `devDependencies` v rámci semver rozsahů: `@cloudflare/vitest-plugin` `1.10.1 → 1.10.4`, `@cloudflare/workers-types` `5.20261129.1 → 5.20261203.1`, `wrangler` `4.169.1 → 4.171.1` (tranzitivní `ws` na `8.23.1`).
  - `npm audit --audit-level=low` klesl ze **4 high na 0 zranitelností**; `npm test` **55/55 PASS**, `npm run typecheck` **0 chyb**.
  - Hlavní major přechod `vitest` 5.x byl záměrně ponechán stranou (nevyžaduje jej žádná zranitelnost; bez nasazování workeru).

---

## 6. Archivované historické sondy (`f54af4c`), HLOD v1 a přechodné wrappery (`de4bee4`)

### 6.1 Archiv `archive/historical-probes/` (29 souborů, pod `archive/.gdignore`)
Všechny přesunuté soubory měly 0 aktivních volajících v produkčním kódu, testech, CI i aktivních `.ps1` skriptech; původní `.gd.uid` byly odstraněny. Obnovení z revize `559a07f` je popsané v [archive/README.md](../archive/README.md).
- **Z `experiments/` (6):** `chimney_smoke/renders.gd`, `lamps/static_light.gd`, `view3d/build_probe.gd`, `view3d/road_surface_probe.gd`, `view3d/sync_probe.gd`, `view3d/tunnel_surface_probe.gd`.
- **Z `tools/` (23):** `ballast_scan.gd`, `building_aids_capture.gd`, `fieldroad_capture.gd`, `fog_capture.gd`, `forest_hlod_probe.gd`, `gpu_cost_check.gd`, `gravel_capture.gd`, `grove_thin_probe.gd`, `left_turn_capture.gd`, `lod_silhouette_capture.gd`, `meadow_capture.gd`, `process_cost_probe.gd`, `railside_capture.gd`, `railside_cost.gd`, `road_bend_capture.gd`, `road_sign_capture.gd`, `shore_capture.gd`, `surface_flicker_probe.gd`, `tap_crossing_capture.gd`, `traffic_scaling_probe.gd`, `traffic_step_probe.gd`, `tree_lod_stats.gd`, `weather_probe.gd`.
- Všechny historické studie a JSON benchmarky v `work/` (včetně `work/benchmarks/`) zůstaly beze změny.

### 6.2 Vyřazení HLOD v1 a revize přechodných wrapperů (`de4bee4`)
- **HLOD v1:** splněny všechny podmínky vyřazení — zamítnutý `clump` HLOD v1 neměl aktivního volajícího v produkci, HLOD v2 (`build_trees`) je aktivní a ověřený v testech i v `experiments/view3d/comparison.gd`. Odstraněno **−240 / +44 řádků** napříč `forest_hlod.gd` (nyní 140 řádků), `model_lod.gd`, `scenery.gd`, `render_options.gd`, `world_view.gd`, `experiments/view3d/comparison.gd`, `painted_view_checks.gd` a `view_test.gd`.
- **Přechodné wrappery z III-A/III-B:**
  - **Odstraněno (0 volajících):** `BoatModels.wake_hull`.
  - **Ponecháno (aktivně používané v testech nebo experimentech):** `Roads.crossings`, `Walkways.crossings`, `ViewMode.render_profile`, `WorldView.SCALE`, `RoadSidewalks.BUILDING_KINDS`, `SurfaceDetails.weak`/`painted_ground`, `ShadowCompatibility.required`.

---

## 7. Relativní PC A/B měření výkonu (IV-E)

- **Prostředí a metodika:** Windows PC, NVIDIA RTX 4060 Laptop GPU, 1280×720, `experiments/view3d/benchmark.gd --gameplay-smoke`, reálný herní renderer (`model_lod_enabled = true`, `game_ui = true`), sekvenční běhy bez souběžné zátěže, ověřená ujetá vzdálenost vozidel (`train_distance = 2753,6`, `car_distance = 15 877–17 502`).
- **Porovnávané revize:** **A** = `7fa4150` (`main` po III-B) vs. **B** = `ebe265d` (`maintenance/iv-tooling-performance`).
- *Metodická poznámka:* PC výsledky slouží výhradně k ověření regresí a CPU rozpadu; nelze z nich dovozovat mobilní FPS na Adreno 610 (Tab A7) ani PowerVR (Moto G73).

### 7.1 Střídavé uncapped `regular` (`A1 → B1 → B2 → A2`, `--uncapped`)

| Scéna | A1 P95 (ms) | A2 P95 (ms) | A průměr P95 (ms) | B1 P95 (ms) | B2 P95 (ms) | B průměr P95 (ms) | Draw calls (B) |
|---|---:|---:|---:|---:|---:|---:|---:|
| `baseline_overview` | 7,33 | 7,71 | 7,52 (CPU 4,06) | 7,48 | 9,66 | 8,57 (CPU 4,62) | 825,9 |
| `baseline_close` | 7,16 | 7,82 | 7,49 | 7,47 | 9,73 | 8,60 | 809,8 |
| `baseline_cab` | 7,69 | 7,80 | 7,75 | 8,78 | 9,53 | 9,15 | 288,2 |

- **Ověření rozptylu `geometry_build_ms` z III-B (všech `n = 24` uncapped `regular` scén):**
  - **A (`7fa4150`):** medián **307,0 ms** (rozsah 286,0 – 420,7 ms; rozptyl ~47 %).
  - **B (`ebe265d`):** medián **314,1 ms** (rozsah 289,1 – 367,5 ms; rozdíl mediánů **+2,3 %**, zcela uvnitř běžného OS/teplotního rozptylu na Windows).
  - V uncapped `stress` byla větev **B** dokonce rychlejší (`368,1 → 336,2 ms` overview, `348,1 → 335,6 ms` cab).
- **Závěr k `geometry_build_ms`:** rozdíl +4,5 až +8,5 % hlášený jednorázově v III-B byl šum jednoho běhu, nikoli skutečná regrese.

### 7.2 Uncapped `stress` a standardní VSync `regular`

| Profil / scéna | A P95 (ms) | B P95 (ms) | B CPU (ms) | B GPU render (ms) | B `sync_camera` (ms) | Draw calls (B) |
|---|---:|---:|---:|---:|---:|---:|
| `stress` uncapped — `overview` | 14,17 | **13,80** | 9,19 | 2,31 | 2,97 | 917,7 |
| `stress` uncapped — `close` | 13,44 | **13,90** | 9,11 | 2,18 | 2,91 | 902,4 |
| `stress` uncapped — `cab` | 13,57 | **13,51** | 9,12 | 1,88 | 2,92 | 314,9 |
| `regular` VSync — `overview / close / cab` | — | **8,43 / 8,43 / 8,41** | — | — | — | 825,9 / 809,8 / 288,2 (VRAM 128,5 MiB) |

- **Rozhodnutí o optimalizacích:** na PC má `stress` P95 13,5–13,9 ms (2,4× pod limitem 33,3 ms) a bez nové regrese. Podle pravidla „žádné spekulativní mikrooptimalizace bez prokázaného zisku“ nebyla v IV-E nasazena žádná umělá optimalizace; případné cílené zásahy do výkonu proběhnou až po měřeních na fyzických zařízeních (Tab A7 / Moto G73).

---

## 8. Stav měření na zařízeních a matice IV-F

### 8.1 Živé měření na Moto G73 (`100.80.203.28:34393`, `1e895dc`)
- Po obnovení portu bezdrátového ladění (`34393`) proběhly všechny 3 herní běhy nad jedním sdíleným APK z `7fa4150` (`-KeepInstalled`, `-ReuseInstalled`, `cz.vlacky.hra.benchmark` ponechán nainstalovaný, ověřená ujetá vzdálenost `train_distance_world` 1 550–2 816 m a `car_distance_world` 5 977–31 939 m). Data uložena v [work/benchmarks/3d-gameplay-moto-g73-2026-12-07.json](benchmarks/3d-gameplay-moto-g73-2026-12-07.json).
- **Výsledky (limit Moto G73: P95 ≤ 33,3 ms):**
  - `regular/gameplay`: **6 / 7 režimů pod 33,3 ms** (`map` 22,3, `parking` 21,2, `depot` 22,0, `near` 21,0, `driver` 30,0, `driver_fog` 33,0 ms); **`cab` 33,9 ms** (+0,6 ms nad limitem).
  - `stress/gameplay`: **5 / 7 režimů pod 33,3 ms** (`map` 27,7, `parking` 31,4, `depot` 30,9, `near` 31,8, `driver_fog` 32,3 ms); **`cab` 35,8 ms** (+2,5 ms) a **`driver` 33,5 ms** (+0,2 ms).
  - `regular/gameplay_forest`: **6 / 6 režimů pod 33,3 ms** (21,3–22,7 ms P95).
  - Mezery běhu: `video_memory_bytes` skript nevrací; baterie/teplota nezaznamenány; Galaxy Tab A7 ani A/B porovnání proti `4bca66f` zatím neproběhly.

### 8.2 Připravená měřicí matice pro Galaxy Tab A7 a Moto G73
Pravidla: vždy **`-KeepInstalled`** a **`-Device <id>`**, ponechat oznámení Family Linku zapnutá, plynulost posuzovat dle **P95 celého snímku při reálném provozu** (vozidla explicitně rozjetá, ověřená ujetá vzdálenost; ne pevný krok 1/60 s).

| Oblast měření | Scény / zátěž | Cíl Galaxy Tab A7 | Cíl Moto G73 | Poznámka / stav |
|---|---|---|---|---|
| 3D reálný provoz (`gameplay`, `model_lod_enabled = true`) | `regular` + `stress` (`overview`, `close`, `cab`, `chase`) | **P95 ≤ 40,0 ms** (25 FPS) | **P95 ≤ 33,3 ms** (30 FPS) | Oddělit průměr, P95 a špičky; hlídat `train_distance` a `car_distance` |
| Velký generovaný 3D svět + HLOD v2 | Nadhled, zblízka, kabina, přiblížení/oddálení kolem prahu HLOD | P95 ≤ 40,0 ms, bez přepínacích špiček | P95 ≤ 33,3 ms (hlavně kabina + zblízka na PowerVR) | Ověřit po vyřazení HLOD v1 |
| 2D dlouhé tahy a stavební pomůcky | `road_preview_diagnostics` (`road_grid45`, `open_road_grid45`, dlouhý tah, lampy, chodníky) | Bez půlsekundových záseků | Změřit základní profil (zatím jen na A7) | Samostatně od 3D P95 |
| Přestavba 3D po úpravě | Úprava 1 buňky velkého světa, `painted_prepare`, `ground_shadows` | Ověřit proti 1,0–1,3 s (dříve 3,1–3,7 s) | Ověřit asynchronní doplnění masek (1,2 s) a večera (2,2–2,5 s) | Sledovat `geometry_build_ms` i první GPU snímek |
| Sezóny, večer, mlha | Zima / jaro / léto / podzim, večer + lampy, mlha (85 % rozlišení) | P95 ≤ 40,0 ms (s mlhou + pojistkou) | P95 ≤ 33,3 ms + kontrola PowerVR rozlišení 1,25 ↔ 1,5 | Ověřit i návrat ostrosti po vypnutí mlhy |
| Dlouhý běh, stabilita a paměť | Souvislé 3D/2D hraní s provozem + přechody 2D ↔ 3D | Stabilní P95 bez termálního pádu a bez OOM | Stabilní P95, teplota, paměť | Doplnit po běžném hraní s dítětem |

---

## 9. Nezávislé review a před-merge opravy

### 9.1 Kolo 1 — Codex Sol 6.2 Medium (`7fa4150..ebe265d`)
Review kompletního diffu nahlásilo **0× P1, 4× P2, 1× P3**; všech 5 nálezů bylo ověřeno a zapracováno v commitu `7e4f123`:
1. **P2 — CI cache bezpečnost (`tests.yml`, `nightly.yml`):** vyžadovat `steps.godot-cache.outputs.cache-hit == 'true'` i obě binárky (`_win64_console.exe` + `_win64.exe`), jinak čistě smazat `bin` a ověřit SHA-512.
2. **P2 — `save_reload` teardown (`tests/play_simulation_test.gd`):** zastavit zpracování starého světa už před teardown čekáním na audio + přidat kontrolu do self-testu.
3. **P2 — Zpětná kompatibilita replayů (`play_simulation_test.gd`, `docs/dev/testing.md`):** verzování nových deterministických replayů jako `format: 2` při zachování přehrávání `format: 1`.
4. **P2 — USB reconnect (`tools/android-common.ps1`, `tools/experiment-3d-android.ps1`):** opraveno neplatné `adb reconnect <serial>` → `adb -s <serial> reconnect`, přidány 4 jednotkové kontroly v `tools/test-android-tools.ps1`.
5. **P3 — Obnova stavu harnessu (`tests/simulation/play_gesture.gd`):** obnovovat jen uzly, které před `view_switch` skutečně běžely (`is_processing()`), a původní `Engine.time_scale`.

### 9.2 Kolo 2 — Před-merge opravy (`4781d51`, `af15a01`, `408ce89`) a review Claude Sonnet 5.5 Medium
Po kontrole nočních simulací a otevřených testovacích bodů byly delegovány a zapracovány 3 samostatné commity (OpenCode `deepseek-v4.1-flash`, `max`):
1. **`4781d51` (`tests/building_simulation_test.gd`):** sémantické porovnání úhlů modulo `TAU` (`angle_difference`) výhradně pro `ANGLE_KEYS := {"rotation", "carousel"}` + 10 nových samo-kontrol (`±π`, `±TAU`, záporné případy pro `offset`/`length`). Opravilo selhání noční simulace `seed 202612071`, krok 53 (`181/0`), replay `road-middle-join.json` (`9/0`) i stálé seedy `731,2026,42` (`526/0`).
2. **`af15a01` (`tests/forest_view_checks.gd`, `scripts/wish_art.gd`):** `--forest-only` nebyl volán z plného `view_test.gd` a zastarale hledal `MeshInstance3D` místo `Sprite3D` ze sdíleného atlasu `WishArt`; nově ověřuje slot atlasu a `WishArt.pennant_flag(...)` (`--forest-only` **64/0**, `-Suite view` **1 141/0**).
3. **`408ce89` (`scripts/rail_feature.gd`, `tests/play_simulation_test.gd`):** skutečný únik `AudioStreamPlayer` + `AudioStreamPlayerInternal` u sond uvolněných před vložením do stromu (`Main.Snowman.new()` v `play_ops._snowman_point`). Přesun tvorby `_sound` do `RailFeature._ready()` odstranil celý únik: `Village` `--seeds=101,2026 --steps=30 --verbose` **234 327/0, 0 ObjectDB úniků**, `simulate_play -SelfTest` **2 747/0, 0 úniků**, `Play` **3 015/0, 0 úniků**, `Full` **6 211/0**.
- **Nezávislé review `04a0ca4..408ce89` (Claude Sonnet 5.5 Medium):** **0× P1, 0× P2**, 3× P3 (neúplný výčet menších úhlových klíčů v `ANGLE_KEYS` mimo `rotation`/`carousel`, vazba `--forest-only` na interní atlas místo GPU pixelů a `wish_spec()` klíč; bezpečnost `RailFeature._ready()` ověřena napříč všemi 11 podtřídami).

---

## 10. Otevřené a neověřené body (bez zamlčování)

1. **Fyzická zařízení (Galaxy Tab A7 + A/B proti `4bca66f`):** Moto G73 má změřené 3 běhy na `7fa4150` (viz sekce 8.1; `cab` 33,9 / 35,8 ms a `stress/driver` 33,5 ms mírně nad 33,3 ms); Galaxy Tab A7 a párové srovnání proti `4bca66f` zůstávají pro Maintenance V.
2. **Skutečný cold/warm cache-hit v GitHub Actions:** ověřuje se při sloučení do `main` a následném běhu CI.
3. **Předexistující exit warning v `world_input`:** při běhu `Full` vypisuje `world_input` 3 `ObjectDB` instance (`Node2D` + `AudioStreamPlayer` + `AudioStreamPlayerInternal`) a 1 `CanvasItem` RID — ověřeno jako předexistující už před těmito opravami (`04a0ca4`).
4. **Duplicitní teardown bloky v testech:** protože únik `Village` byl v `RailFeature._ready()`, sjednocení teardownu mezi `play_suite_base`, `play_simulation_test`, `view_test` a `building_simulation_test` zůstává volitelným drobným úklidem.
5. **Otevřené herní rozhodnutí z `PLAN.md` (P3):** zda kroky postaviček (`scripts/produce_takers.gd:85–91`) patří do historie Zpět/Znovu — záměrně neměněno bez rozhodnutí o pravidlech hry.
6. **`vitest` 5.x v `server/upload-worker`:** major upgrade záměrně odložen (0 otevřených zranitelností).

---

## 11. Připravenost na Maintenance V

Větev `maintenance/iv-tooling-performance` je po sloučení připravena na závěrečnou fázi **Maintenance V**:
- **Zmrazené úlohy T1–T4 (srovnání před/po):** porovnání efektivity AI agentů proti referenční revizi před Maintenance II (`work/maintenance-benchmarks.md`).
- **Měření na fyzických zařízeních:** provedení připravené matice IV-F na Galaxy Tab A7 (`P95 ≤ 40 ms`) a Moto G73 (`P95 ≤ 33,3 ms`) včetně případných cílených výkonových oprav podložených měřením.
- **Závěrečné vyhodnocení celého údržbového okénka (I–V)** a rozhodnutí o dalším funkčním rozvoji z `PLAN.md`.
