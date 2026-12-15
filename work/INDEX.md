# Rejstřík složky `work/`

Složka obsahuje pracovní studie, benchmarky a návrhy. Nečti ji celou. Nejdřív najdi skupinu níže a otevři jen relevantní soubor. Historické studie jsou uzavřené podklady pro rozhodnutí, ne aktuální pravidla.

## 1. Aktivní reference

Soubory, které se čtou při práci a udržují se.

- `ai-workflow.md`: role agentů, delegování, Relay a kvóty
- `ai-workflow-evidence.md`: naměřená spotřeba a kvóty při použití AI workflow
- `maintenance-audit.md`: audit architektury a efektivity AI (Maintenance I)
- `maintenance-benchmarks.md`: zmrazené úlohy T1–T4 a protokol měření (Maintenance II)
- `maintenance-ii.md`: výsledky Maintenance II (izolace sondy, AI kontext, rozdělení testů)
- `maintenance-iii-a.md`: výsledky Maintenance III-A (preload cykly, mrtvý 3D kód, rozhraní Main/WorldState, DDA O(1), sjednocené konstanty)
- `maintenance-iii-b.md`: výsledky Maintenance III-B (zúžení privátních kontraktů, parita ukládání/historie `entity_state.gd`, instanční `RenderOptions`, A/B měření PC výkonu a release export)
- `maintenance-iv.md`: výsledky Maintenance IV (stabilita testů, determinismus a doprava v simulacích, CI cache + `upload-worker`, archivace sond, odstranění HLOD v1, PC A/B výkon a matice měření na zařízeních)
- `maintenance-v.md`: závěrečné vyhodnocení celého údržbového okénka I–V (metriky před/po, tokeny T1–T2, CI cache, ABBA PC výkon, otevřený mobilní dluh a dlouhodobý režim)
- `maintenance-vi.md`: Maintenance VI (dokončeno 2026-12-10): audit zbytečné 2D/3D práce, výsledky etap VI-A až VI-E a závěrečné shrnutí (kap. 15); podklady `maintenance-vi-a-2d-audit.md`, `maintenance-vi-a-3d-audit.md`, `maintenance-vi-a-measurement.md`
- `maintenance-vi-b1-benchmarks.md`: VI-B1 fáze 1, fixtury S1–S4 a ověření aktivity; `maintenance-vi-b1-results.md`: VI-B1 fáze 2, A/B měření B1A–B1D na PC a A7, diagnostika a meze; `maintenance-vi-b1-final-a7.md`: protokol finálního A7 ABBA s vypnutou pojistkou a pamětí
- `maintenance-vi-b2-smoke.md`: VI-B2-A (zamítnuto) experiment E3, cena 2D kouře a páry ve 3D, scénář S5, A–D a rozhodnutí
- `maintenance-vi-b2-landscape-atlas.md`: VI-B2-B/C (zamítnuto) analýza `Landscape._prepare_pending`, `VehicleAtlas` a `RoadCar`; měření krajiny PC: [benchmarks/maintenance-vi-b2-b-pc-2026-12-09.json](benchmarks/maintenance-vi-b2-b-pc-2026-12-09.json)
- `maintenance-vi-b2-mobile.md`: VI-B2 mobilní měření na Moto G73 5G (kouř S5 A/B/C/D, B2B na S4, produkce tablet/gameplay, přepnutí a paměť); Galaxy Tab A7 neověřena
- `maintenance-vi-c-results.md`: VI-C (diagnostika, uzavřeno bez změny) zbytková práce 3D stromu ve 2D: lampy, static lamp, FigureMove, doběh masek, paměť a reset; PC + jeden běh A7; JSON [benchmarks/maintenance-vi-c-2d-after-3d-2026-12-09.json](benchmarks/maintenance-vi-c-2d-after-3d-2026-12-09.json)
- `maintenance-vi-e5-plan.md`: návrh E5, diagnostika pomalých snímků na A7 (P50 vs P95), minimální měřicí sada; provedeno, viz výsledky
- `maintenance-vi-e-results.md`: VI-E závěrečné zkrácené A/B 0.32.0 (`O1+O2`) vs produkce VI (`stress`, S2, S3 na A7, okno 30 s + ustálená část), bez regrese; Moto G73 nezměřen
- `maintenance-vi-e5-results.md`: E5 výsledky, harness `hitch_gameplay` (sondy i `-HitchNoProbes`), M0 režie sond a M1 atribuce pomalých snímků na A7 (primární vs následné, H1–H5, čistý běh bez sond); volitelné `-SteadyFromSeconds` v běžném benchmarku
- `maintenance-vii-a.md`: Galaxy Tab A7, diagnostika pomalých snímků ve scéně Character Art VI, izolace zátěže v `regular` a párové srovnání se zdrojem 0.35.0
- `maintenance-vii-b.md`: optimalizace obnovy přání, funkční parita, rozpad CPU na PC a srovnání plynulosti na Galaxy Tab A7
- `maintenance-vii-c.md`: Galaxy Tab A7, srovnání fyzického 3D bufferu, frame guard a snímky z displeje
- `maintenance-vii-d.md`: rozpad synchronizace 3D, předpočet silniční výšky a potvrzení CPU úspory na Galaxy Tab A7
- `maintenance-vii-summary.md`: závěrečné společné měření na Galaxy Tab A7 a předání Maintenance VII pro integraci
- `maintenance-viii.md`: Maintenance VIII-A — statický audit architektury a AI kontextu (A1/A2), baseline časů testů a importu a kritické cesty Full (A3), nástroje (A4) a protokol baseline T1/T2/T5 vč. pilotu (A5); návrh etap VIII-B–F; data [benchmarks/maintenance-viii-a-static-2026-12-15.json](benchmarks/maintenance-viii-a-static-2026-12-15.json) a [benchmarks/maintenance-viii-a-testing-2026-12-15.json](benchmarks/maintenance-viii-a-testing-2026-12-15.json)
- `character-art-vi.md`: Character Art VI — VI-A animace chůze vertex shaderem, VI-A2 pevné části bez vlastního shaderu (dlouhodobý kompatibilní fallback, funkčně ověřeno na Moto G73), VI-A3 gait (profil `cubic` přijat uživatelem jako výchozí při zapnuté animaci; naklánění trupu jen dokumentovaný experiment), A7 společné ověření shaderu a pevných částí na Galaxy Tab A7, limit animovaných a realistické A7 měření (24 chodců, limity 32/16)
- `character-art-vi-b-plan.md`: původní návrh VI-B (provedeno, skutečný výsledek je v `character-art-vi-b.md`)
- `character-art-vi-b.md`: VI-B animace všech 18 vzhledů a sezónního oblečení, audit geometrie, PC A/B
- `character-art-vi-c.md`: VI-C animace pěti dřevěných zvířátek shaderem a pevnými částmi
- `character-art-vi-integration.md`: VI-Integration I — společný limit, cache a životnost instancí, review, měření na PC, A7 a G73 (`benchmarks/character-art-vi-integration-{pc,mobile,scaling}-2026-12-12.json`)
- `world-state.md`: čtecí API a vlastnictví stavu světa
- `release-actions.md`: vydávání z GitHub Actions
- `crash-reporting.md`: hlášení chyb přes Sentry
- `building-aids.md`, `building-aids-2.md`: stavební pomůcky a jejich druhá etapa

## 2. Výkon, benchmarky a měřicí reporty

Naměřená čísla a profily. Čísla se neupravují odhadem; nová měření patří do `benchmarks/`.

- [Benchmark vedoucích AI agentů](ai-leader-benchmark.md) – průběh, kvóty a nezávislé posouzení opravy kolotoče ve třech bězích
- `benchmarks/`: JSON výsledky měření (Tab A7, Moto G73, PC); `latest/` je poslední běh, `optimization-baseline/` výchozí stav; závěrečné údržbové běhy: `3d-gameplay-tab-a7-2026-12-07.json` (A/B `4bca66f` vs `4f20c08`), postavy O/C na Tab A7 `character-art-ii-tab-a7-2026-12-08.json` (`9a664de`) a kontrola doladěného C `character-art-ii-tab-a7-final-2026-12-08.json` (`0ef71a6`) s manifestem geometrie `character-art-ii-final-2026-12-08.json`, `3d-gameplay-moto-g73-2026-12-07.json` (`7fa4150`), cache postav C/P/O `character-art-iii-v2-2026-12-08.json`, A/B rozmanitých vzhledů C/D na Tab A7 `character-art-iii-a7-2026-12-08.json`, Performance Recovery variant postav C/D/E/F/G/GA na PC `character-art-iii-perf-pc-2026-12-08.json` a na Moto G73 `character-art-iii-perf-moto-g73-2026-12-08.json` (`da0a86a`), závěrečné ověření Character Art III na Moto G73 `character-art-iii-final-g73-2026-12-08.json` (`9204c1b`) a na Tab A7 `character-art-iii-final-a7-2026-12-08.json` (`8ba046c`), referenční PC audit 2D/3D režie (Maintenance VI-A) `maintenance-vi-a-pc-2026-12-09.json` (`e9d7262`, `5e54db9`) a měření na Galaxy Tab A7 `maintenance-vi-a-a7-2026-12-09.json`; VI-B1 fáze 2: `maintenance-vi-b1-pc-2026-12-09.json` (`307dfc0`), `maintenance-vi-b1-a7-2026-12-09.json` (`9fedc13`), diagnostika `maintenance-vi-b1-diag-2026-12-09.json`; VI-B2-A experiment E3 `maintenance-vi-b2-smoke-pc-2026-12-09.json`, VI-B2 mobilní G73 `maintenance-vi-b2-mobile-g73-2026-12-09.json`; E5 M0 PC `maintenance-vi-e5-m0-pc-2026-12-09.json`, E5 M1 A7 `maintenance-vi-e5-a7-2026-12-09.json`; VI-C zbytková práce 3D ve 2D `maintenance-vi-c-2d-after-3d-2026-12-09.json`, VI-E závěrečné A/B na Tab A7 `maintenance-vi-e-final-a7-2026-12-10.json`
- `simulations/`: výsledky simulací (`latest.json`, `road-profile-comparison.json`)
- Náklady a výkon: `performance-report.md`, `maintenance-vi-a-measurement.md`, `cpu-cost.md`, `gpu-cost.md`, `render-cost.md`, `fog-cost.md`, `weather-performance.md`, `simulation-performance.md`, `christmas-a7-perf.md`, `android-frame-hitches.md`, `powervr-shadows.md`, `lamps-pc.md`, `forest-road.md`
- 3D měření: `3d-camera-performance.md`, `3d-fog-guard.md`, `3d-pc-experiment.md`, `3d-tablet-experiment.md`, `3d-renderer-comparison.md`, `3d-phone-large-world.md`, `large-3d-world.md`
- Srovnávací JSON: `3d-pc-comparison.json`, `3d-tablet-comparison.json`, `3d-tablet-after-drawing.json`, `3d-tablet-after-merging.json`, `3d-tablet-after-simulation.json`, `3d-tablet-after-traffic.json`
- Reporty testů a simulací: `test-suite-report.md`, `building-simulation-report.md`, `story-simulation-report.md`

## 3. Návrhy herních funkcí

Koncepty a rozhodnutí o funkcích hry.

- Lodičky a plachetnice: `boats-concept.md`, `boats-free-sailing.md`, `boats-model-proposal.md`, `boats-passengers-mvp.md`, `boats-piers.md`, `boat-streams.md`
- Astronomická obloha: `astronomical-sky.md` (koncepce Astronomical Sky I–V, průzkum datových zdrojů, architektura, prototypy a výsledky Etapy I, kontrakt a výsledky Etapy II v §6–§12, souhrn Etapy III Deep Sky v §13); A/B benchmark výkonu PC + Tab A7: [benchmarks/astronomical-sky-i-2026-12-13.json](benchmarks/astronomical-sky-i-2026-12-13.json); Etapa II: [Tab A7](benchmarks/astronomical-sky-ii-a7-2026-12-13.json), [Tab A7 po review](benchmarks/astronomical-sky-ii-a7-final-2026-12-13.json), [Moto G73](benchmarks/astronomical-sky-ii-g73-2026-12-13.json), [průběžné A7](benchmarks/astronomical-sky-ii-interim-a7-2026-12-13.json); Etapa III: [Tab A7 A/B/B/A + PC A/B + standard](benchmarks/astronomical-sky-iii-a7-2026-12-14.json); Etapa IV: [Tab A7 A/B/B/A + planetárium/dalekohled + standard + auto cyklus](benchmarks/astronomical-sky-iv-a7-2026-12-15.json), [Moto G73 A/B/B/A + planetárium/dalekohled (standard)](benchmarks/astronomical-sky-iv-g73-2026-12-15.json)
- Prvky krajiny a hry: `garden.md`, `playground.md`, `rocks.md`, `road-geometry.md`
- Tablet a ovládání: `3d-gameplay-tablet.md` (parkoviště, depo, cestující), `3d-cab-selection.md` (přepínání kabin)

## 4. Historické vizuální a 3D studie, HTML koncepty

Studie vzhledu, LOD a 3D pohledů. Jejich závěry se projevují v kódu jen částečně; ověřuj proti `ARCHITECTURE.md` a aktuálnímu kódu.

- LOD a modely: `3d-model-lod-proposal.md`, `3d-model-lod-tablet.md`, `3d-model-lod-phone.md`, `3d-models-all-platforms.md`, `3d-model-textures-phone.md`, `3d-character-lod.md`, `3d-character-phone.md`, `character-art-ii.md`, `character-art-iii.md`, `character-art-iv.md`, `3d-detail-plan.md`, `lod-silhouette.md`, `forest-hlod.md`
- Character Art IV-A/IV-B (pilot a finální varianta C všech pěti druhů): `character-art-iv.md`, snímky `character-art-iv/` (finální `final-*.jpg`), geometrie `benchmarks/character-art-iv-geometry-2026-12-10.json`, PC A/B O/C `benchmarks/character-art-iv-b-pc-2026-12-10.json`, opakované PC A/B `benchmarks/character-art-iv-b-review-pc-2026-12-10.json`, benchmarkové zahřátí stínové špičky `benchmarks/character-art-iv-b-perf-fix-pc-2026-12-10.json`
- Review IV-B (opory, usazení a kamera, LOD a výměna stylu): `character-art-iv.md#review-iv-b`, PC A/B `benchmarks/character-art-iv-b-review-pc-2026-12-10.json`
- Character Art IV-C (finální ověření v reálném Main a A7 O/C): `character-art-iv.md`, deska `character-art-iv/final-verify.jpg`, mapy `character-art-iv/final-map-O.jpg` a `final-map-C.jpg`, pohled z očí `character-art-iv/final-animal-eye-O.jpg` a `final-animal-eye-C.jpg`, A7 O/C `benchmarks/character-art-iv-c-a7-2026-12-10.json`
- [Character Art IV-C úklid](character-art-iv.md#iv-c-úklid): finální modely C v produkci, ověřovací nástroj a [archiv variant O/A/B/C](https://github.com/radimdvorak/vlacky/tree/archive/character-art-iv-variants).
- [Character Art V](character-art-v.md) (sezónní oblečení: pilot, produkce všech 18 vzhledů ve 2D i 3D a ověření na Galaxy Tab A7; sloučeno a vydáno ve 0.35.0): `character-art-v.md`, rendery v `%TEMP%\vlacky-character-art-v-b-renders3\`, měření geometrie v `%TEMP%\vlacky-character-art-v-b-measure4\measure.json`, A7 běhy v `%TEMP%\vlacky-tablet-3d-*\results.json` a `%TEMP%\vlacky-character-art-v-c-final\`; archivovaná optimalizace 2D zimy ve větvi `experiment/character-art-v-2d-optimization` (zamítnuto, produkčně zůstává tato větev)
- Vzhled a prostředí: `3d-visual-quality.md`, `3d-view-design.md`, `3d-preparation.md`, `3d-painted-tablet.md`, `3d-groves-light.md`, `3d-snow.md`, `3d-weather-phone.md`, `3d-surface-flicker.md`, `3d-road-surface.md`, `3d-tunnel-surface.md`, `hybrid-grove-shadows.md`, `lamps-hybrid.md`, `chimney-smoke-experiment.md`
- Malba a okolí: `painted-fields-roadsides.md`, `painted-meadow.md`, `painted-meadow-organic.md`, `railside-painted-pilot.md`, `tree-trunk-study.md`
- HTML koncepty: `bus-turnaround-concepts.html`, `landscape-concept.html`, `landscape-menu-proposal.html`, `landscape-proposal.html`, `seasons-proposal.html`, `3d-vehicle-controls.html`
- Obrázky a snímky (složky se stejným názvem jako studie): `forest-hlod/`, `large-3d-world/`, `lod-silhouette/`, `painted-fields-roadsides/`, `painted-meadow-organic/`, `railside-painted-pilot/`, `tree-trunk-study/`, `character-art-ii/`, `character-art-iii/`, `release-0.20.0-tablet-check.jpg`

`.gdignore` v této složce brání Godotu v importu obsahu `work/`.
