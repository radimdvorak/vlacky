# Maintenance VI – E5: diagnostika pomalých snímků na Galaxy Tab A7 (návrh)

Stav: **návrh, nic se neměřilo ani neimplementovalo.** Cíl: zjistit, co přesně se děje v nejpomalejších snímcích, protože P50 `stress` 3D na A7 je 31,8–35,8 ms, ale P95 41–52 ms ([maintenance-vi.md](maintenance-vi.md), kap. 3). 2D kresba tuto mezeru nevysvětluje (VI-B1, VI-B2). Není to nový obecný audit.

## 1. Co už existuje (použít, nepsat znovu)

| Nástroj | Co umí | Mezera pro E5 |
|---|---|---|
| `experiments/view3d/hitch_recorder.gd` | kruhový buffer 600 snímků bez alokací; při snímku přes práh uloží okolí (40 před, 30 po). Sloupce: `frame_ms`, `update_ms`, `render_ms`, `before_ms`, `camera_ms`, `lod_ms`, `sync_ms`, `traffic_ms`, `train_ms`, `lod_changes`, `builds`, `guard`, `viewport_w`, paměť. Dokumentace: [android-frame-hitches.md](android-frame-hitches.md) | recorder sondy zapíná vždy (běh s ním není čisté měření plynulosti); prahy 100 / 66,7 ms (pro A7 `stress` je třeba ~45 ms); profily `hitch_world*` **vyžadují vlastní uložený svět** (`-WorldFile`), ne fixturu `stress`; jen 5 sond |
| `CpuProbe` (`scripts/cpu_probe.gd`), zapnuté sondy v produkčním kódu | `traffic.process`, `traffic.grid_build`, `traffic.advance` (za auto), `traffic.grid_index`, čítače `traffic.substeps`, `traffic.frames_with_steps`; `train.process`; `view.sync` a podsondy `view.environment`, `boats`, `payloads`, `gates`, `depots`, `playgrounds`, `gardens`, `switches`; `state.read_*`; `controller.camera`, `controller.model_lod`, `controller.snow` | agregace za celý běh (součty, `longest`), ne po snímcích; podsondy nejsou ve sloupcích recorderu |
| Harness `stress` + `S1–S4`, `-FrameGuard off`, ověření ujeté vzdálenosti | produkční živý provoz, kauzální A/B bez změny rozlišení | – |
| `ModelLOD.update` dělený na řezy 4 ms (android-frame-hitches.md) | periodický skok už **opraven** | ověřit jen jako vyloučení (`lod_ms`) |
| `RoadTraffic` strop dohánění `MAX_FRAME_CATCH_UP` a `SLOW_FRAME_STEP = 1/20` | zpětnovazební spirála „pomalý snímek → víc podkroků → pomalejší snímek“ je **už ošetřená** (`road_traffic.gd:62–74`) | ověřit čítačem `traffic.substeps / frames_with_steps` v pomalých snímcích, ne znovu analyzovat |

## 2. Hypotézy, které sada rozliší

1. **Jednosystémová špička:** v pomalých snímcích je jedna sonda mnohem nad svým mediánem (`traffic.process`, `view.sync` nebo jedna z jeho podsond). Kandidáti na přestavbu datové struktury: `traffic.grid_build` (od 12 aut, jednou za podkrok), `_take_snapshot` a `_closed_memo = {}` (alokace za podkrok), `view.payloads`/`view.boats`.
2. **Periodická práce** (rozestup sám identifikuje jen periodu, ne operaci: `ModelLOD`, `LampLighting` a `Depot._in_doorway` mají 0,25–0,26 s a v ±10 % se překrývají; `stress` navíc nemá lampy. Konkrétní operaci určí až sonda nebo A/B v navazujícím kroku): pomalé snímky mají pravidelný rozestup shodný s periodou `ModelLOD` (≈ 0,26 s), `LampLighting` (0,25 s), `Depot._in_doorway` (0,25 s), `Main._refresh_wishes` (0,4 s, $O(N^2)$), `WaitingInvitations` (0,5 s) nebo s přestavbou `view.sync`.
3. **Alokace a GC / přestavby struktur:** skoky v `Performance.OBJECT_COUNT` / `OBJECT_NODE_COUNT` nebo `builds` ve stejném snímku. `memory_static_bytes` je na Androidu 0 (nedostupný monitor), použít počty objektů.
4. **Render, čekání a frame guard:** vysoký `before_ms`/`render_ms` při nízkém `update_ms` (GPU, v-sync, tepelné omezení); změny `guard` a `viewport_w` v pomalých snímcích; srovnání guard zapnutý vs `-FrameGuard off`.
5. **Rovnoměrný posun (zátěž/teplota):** všechny sondy jsou v pomalých snímcích o málo vyšší, žádná dominantní – pak jde o rozptyl platformy, ne o jednu operaci, a E5 končí závěrem „mimo kód“.

## 3. Minimální měřicí sada

Bez nových obecných nástrojů; drobné rozšíření recorderu a jeden souhrnný skript.

**Úpravy harnesse (jen `experiments/`, `tools/`, žádné produkční optimalizace):**
1. Nový profil `hitch_gameplay`: `HitchRecorder` připojený k běžnému realtime měření fixtury `stress` (pohledy `near`, `cab`; `driver` volitelně), bez nutnosti `-WorldFile`; parametry `threshold`/`minor_threshold` (45 ms pro A7, ~25 ms pro PC dry-run) místo pevných 100 / 66,7.
2. Sloupce navíc: `view.environment/boats/payloads/gates/depots/playgrounds/gardens/switches`, `traffic.grid_build`, `traffic.advance` (součet za snímek), čítač podkroků za snímek, `OBJECT_COUNT`, `OBJECT_NODE_COUNT`, příznak změny `guard` a **zbytek** `update_ms − Σ sond` (nesledovaný kód: 2D `_process`/`_draw`, `Main._refresh_wishes`, `WaitingInvitations` aj.). Vše přes existující rozdíly `CpuProbe` (jako dnes u 5 sond), bez alokací v hot cestě.
3. Souhrn (`tools/hitch-summary.ps1`, PowerShell nad JSON): pro pomalé snímky (≥ práh) tabulka „dominantní přispěvatel“ (sonda s největším přebytkem nad svým mediánem), histogram rozestupů mezi pomalými snímky (rozpoznat periodu), podíl pomalých snímků se skokem `builds`/`OBJECT_COUNT`/změnou `guard`, rozdělení `update_ms` vs `render_ms`/`before_ms`.

**Běhy (A7, `-KeepInstalled`, `-Device`, jen `cz.vlacky.hra.benchmark`, ověřit teplotu):**

| # | Konfigurace | Délka | Účel |
|---|---|---|---|
| M0 | PC suchý běh `hitch_gameplay` (`stress`, `near`) | 2 × 60 s | ověřit, že záznam a souhrn fungují, a cenu sond (porovnat P95 se sondami a bez nich, přípustný posun < 1 ms) |
| M1 | A7, `stress`, `near` + `cab`, `-FrameGuard off` | 2 × 60 s na pohled | základní atribuce pomalých snímků bez vlivu guardu |
| M2 | A7, stejné, **produkční guard**, recorder zapnutý | 60 s na pohled | souvislost špiček s guardem a rozlišením (atribuce, ne plynulost); plynulost s guardem bez sond je už v existujících produkčních bězích |
| M3 | A7, `map` 2D `stress` | 60 s | zda je rozptyl i ve 2D (rozlišení rendereru vs. CPU simulace) |

Celkem ~8–10 minut záznamu na A7 plus příprava. Moto G73 jen volitelně jako druhý bod, pokud A7 nebude. **Neměřit nic jiného**, žádná další ABBA ani sondy po skriptech (`d_begin`).

## 4. Rozhodovací pravidla a výstup

- Pomalý snímek = `frame_ms` ≥ práh. Pro každý zařaď do tříd H1–H5 výše podle pravidel: dominantní sonda > 60 % přebytku nad mediánem → H1; rozestupy shodné s periodou ±10 % u ≥ 50 % pomalých snímků → H2; skok objektů/`builds` → H3; `before_ms + render_ms` tvoří většinu přebytku nebo změna `guard` → H4; **zbytek `update_ms − Σ sond` tvoří většinu přebytku → H1n „nesledovaný kód“** (další krok: jedna nová hrubá sonda podle podezření, ne H5); jinak H5.
- Podle podílu tříd: H1 s `traffic.*` → samostatná etapa dopravy (mimo Maintenance VI, vyžaduje schválení; simulace se mění jen se samostatným schválením); H1 s `view.*` → etapa `view.sync`; H2 → konkrétní periodická operace; H3 → konkrétní struktura; H4/H5 → VI-C nepomůže, výsledek jen zdokumentovat.
- Výstup E5: `work/maintenance-vi-e5-results.md` + JSON, tabulka podílu tříd, tři nejhorší snímky s rozpisem sond, jednověté doporučení.

## 5. Meze

- Žádná produkční optimalizace v E5. Pokud se prokáže konkrétní příčina, další krok je samostatně schválený úkol.
- VI-C zůstává podmíněná fixturami s lampami a `-Post3dDiag` na Androidu; společný pomocník O1 se nezavádí (VI-D).
- Sondy ovlivňují měření (VI-A: detailní per-skriptové sondy +3,8–6,0 ms/f na A7 ve 3D); proto M0 a pouze hrubé sondy. Recorder sondy zapíná vždy, takže M1–M3 jsou atribuce, ne plynulost; plynulost se nepřeměřuje.
- Vyžaduje připojený A7 (v VI-B2 nebyl připojen). Pro nový tablet je nutné párování a `-Device <id>`.
