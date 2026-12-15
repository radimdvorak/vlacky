# Maintenance VI-B2: mobilní měření na Moto G73 5G

**Stav: zamítnuto, produkční kód nezměněn (stav po VI-B1). Experimentální implementace a přepínače (`B2B`, `K1*`) jsou jen ve větvi `archive/vi-b2-experiments` @ `962b3aa`; příkazy v dokumentu s těmito přepínači fungují jen tam.**

- **Datum:** 2026-12-09
- **Větev:** `relay/jsi-pracovn-agent-benchmarky-v-repozit-i`, základ `maintenance/vi-b2-rendering-optimization` @ `792e620`
- **Zařízení:** Moto G73 5G, USB `<G73 serial>`, Android 14 (SDK 34), PowerVR B-Series BXM-8-256, displej 1080×2400, okno benchmarku 1600×720, balíček `cz.vlacky.hra.benchmark`
- **Galaxy Tab A7:** v době měření **nebyl připojen** (`adb devices -l` ukázalo jen G73), takže tablet ani limit P95 ≤ 40 ms nejsou ověřené.
- **JSON:** [benchmarks/maintenance-vi-b2-mobile-g73-2026-12-09.json](benchmarks/maintenance-vi-b2-mobile-g73-2026-12-09.json)
- **Stav:** 19 měřicích běhů (S5 ramena A/B/C/D a B2B-off, S4 A/B, produkční konfigurace, dva switch diag) hotových; všechny scénářové běhy `ok:true`. Produkční kód v `scripts/` se neměnil.

## 1. Co se měřilo

| Část | Scénář | Ramena | Frame guard |
|---|---|---|---|
| Kouř (B2-A) | `stress` + S5, pohledy `map,near,cab` | A = produkce, B = `K1DRAW`, C = `K1DRAW+K1UPD`, D = C + `K1REBUILD`, A-B2B = produkce bez `B2B` | `off` (stejné rozlišení ramen) |
| Krajina (B2-B) | `stress` + S4, plná sada 11 pohledů | A = produkce s `B2B`, B = bez `B2B` | `off` |
| Produkce | `stress` a `regular`, profil `tablet`; `stress` profil `gameplay` | produkce | `on` (výchozí), jednou `off` |
| Přepnutí a paměť | S4 a `stress`/`gameplay` | produkce | `on` |

V době měření byl produkční seznam na pracovní větvi `O1+O2+B1A+B1B+B1C+B1D+B2B` (stav archivní větve `archive/vi-b2-experiments`); **B2B byl později zamítnut a skutečná produkce je `O1+O2+B1A+B1B+B1C+B1D`**. Kandidáti kouře zůstávají benchmark-only (`K1DRAW`, `K1UPD`, `K1REBUILD`).

## 2. Metodika a meze

- Jedno APK (`cz.vlacky.hra.benchmark`, sestavení z `792e620` + níže popsané úpravy tisku), první běh ho sestavil a nainstaloval přes stávající instalaci, další běhy `-Apk` + `-ReuseInstalled`. Benchmark zůstal nainstalovaný.
- Každý scénářový pohled: 2 s warmup (v cílovém režimu) + 8 s měření (`driver_fog` 20 s), čerstvý svět z jednoho snapshotu. ABBA: S5 `A C D D C A`, S4 `A B B A`, doplňková ramena po dvojicích.
- `-FrameGuard off` u všech scénářových běhů: na G73 guard jinak mění 3D rozlišení podle zatížení, takže by ramena neměla stejné pixely. V JSONu je u všech scénářových případů `guard_level = 0` a stejná `render_size` mezi rameny (`map`/`near` 2000×900, `cab` 2400×1080).
- Teplota baterie před/po běhu 28–33 °C (nejvýše 33 °C), žádná pauza kvůli přehřátí nebyla potřeba; ramena se kvůli teplotě neměnila.
- Mezi běhy 25 s chlazení (90 s při ≥ 40 °C, nenastalo).
- **Co logcat nenese:** start/end blok aktivity (`inhabited_houses`, `smoke_live` na konci) se do 1024B řádku nevejde; v JSONu jsou čítače a `ok`. S5 validace v aplikaci vyžaduje ≥ 6 obydlených domků a vznik páry, `ok:true` tedy tato tvrzení dokládá; `fixture_stats.houses = 12` a fixtura sama selže, pokud nejsou obydlené všechny domky.
- **Vsync:** běhy jsou se zapnutým vsync (60 Hz). Úspora menší než interval snímku se proto nemusí projevit v P50/P95, ale v `main_update`; obojí uvádím zvlášť.
- Diagnostické sondy `CpuProbe` byly z produkčního kódu odstraněny, takže **cena jednotlivých funkcí v µs se na G73 neměřila**. Cenu odhaduji jen z čítačů a rozdílů snímků, čísla neupravuji.

## 3. Úpravy harnesse pro Android (jen `experiments/` a `tools/`)

Delší seznam `perf_fixes` a nové čítače přetekly limit jednoho logcat záznamu (~1024 B). Bez opravy seběhl jen první běh a další spadly na neúplném JSONu:

1. `experiments/view3d/comparison.gd`: aktivita se tiskne jako `BENCH_3D_ACTIVITY` (guard, rozlišení, paměť, `ok`, `problems`) a `BENCH_3D_ACTIVITY_COUNTERS` (čítače). Naměřeno 343–354 B + 790–834 B.
2. `experiments/view3d/tablet_entry.gd`: metadata se tiskne jako `VIEW3D_META` a `VIEW3D_META_TEXT` (`method`, `method_revision`, `switch_diag`); delší seznam oprav a switch diag se do jednoho řádku nevešly.
3. `tools/experiment-3d-android.ps1`: obě druhé linky načte a sloučí; u scénáře navíc ověří, že čítače dorazily (jinak `throw`, aby se tichý výpadek neprojevil jako nuly).

První pokus o S5 (před opravou 1) a první pokus o C1 (před opravou 2) selhaly na uříznutém JSONu a byly zopakovány; do JSONu nejsou. Jeden běh S4-A1 se `switch_diag` má v metadatech uříznuté `viewport`, `vsync` a `warmup` (switch diag se řadí před ně); měření ani switch data to neovlivní. Produkční běhy už mají metadata kompletní.

## 4. Kouř (B2-A): S5 na G73

Příkazy (jedno APK, `-FrameGuard off`):

```powershell
$base = 'O1+O2+B1A+B1B+B1C+B1D+B2B'
.\tools\experiment-3d-android.ps1 -Device <G73 serial> -KeepInstalled -Fixture stress -Scenario S5 `
    -PeopleViews map,near,cab -PerfFixes $base -FrameGuard off -TimeoutSeconds 600
# C: $base+K1DRAW+K1UPD; D: $base+K1DRAW+K1UPD+K1REBUILD; B: $base+K1DRAW; A-B2B: O1+O2+B1A+B1B+B1C+B1D
```

### 4.1 Plynulost (průměr 2 běhů, ms)

| Rameno | Pohled | P50 | P95 | P99 | main | P50 rozptyl | P95 rozptyl |
|---|---|---:|---:|---:|---:|---|---|
| A (produkce) | map (2D) | 22,81 | 29,49 | 38,64 | 17,72 | 22,59–23,02 | 29,39–29,58 |
| A | near (3D) | 24,91 | 29,57 | 41,10 | 20,76 | 24,86–24,97 | 29,33–29,81 |
| A | cab (3D) | 26,62 | 36,72 | 49,65 | 20,20 | 26,60–26,64 | 36,36–37,08 |
| B (`K1DRAW`) | map | 22,70 | 29,14 | 39,32 | 17,52 | 22,63–22,77 | 28,67–29,62 |
| B | near | 25,19 | 29,65 | 41,79 | 20,76 | 25,16–25,23 | 29,60–29,70 |
| B | cab | 26,62 | 36,91 | 51,10 | 19,58 | 26,60–26,64 | 36,69–37,14 |
| C (`K1DRAW+K1UPD`) | map | 22,76 | 29,85 | 40,10 | 17,68 | 22,56–22,97 | 29,48–30,22 |
| C | near | 24,76 | **29,09** | 41,27 | **20,42** | 24,75–24,77 | 29,04–29,13 |
| C | cab | 26,34 | 36,25 | 51,47 | 19,29 | 25,98–26,71 | 35,93–36,57 |
| D (C + `K1REBUILD`) | map | 22,61 | 29,31 | 39,50 | 17,54 | 22,60–22,62 | 29,15–29,48 |
| D | near | 24,89 | **28,68** | 42,10 | **20,49** | 24,86–24,93 | 28,62–28,74 |
| D | cab | 26,33 | 37,12 | 50,53 | 19,35 | 26,21–26,44 | 36,99–37,25 |
| A-B2B (bez `B2B`) | map | 23,12 | 29,21 | 39,21 | 17,51 | 22,38–23,85 | 28,82–29,60 |
| A-B2B | near | 25,21 | 29,57 | 41,77 | 20,82 | 25,02–25,39 | 29,54–29,60 |
| A-B2B | cab | 26,54 | 36,70 | 54,49 | 19,57 | 26,51–26,57 | 36,57–36,83 |

**Čtení:**

- `map` (2D, brána neaktivní) je ve všech ramenech stejná – žádná regrese 2D kresby.
- **`near`:** P95 klesá A 29,57 → C 29,09 → D 28,68 a oba běhy C i oba běhy D leží pod oběma běhy A; rozptyl C (0,09 ms) a D (0,12 ms) je menší než rozdíl. `main` klesá 20,76 → 20,42 (C) / 20,49 (D). Je to malý, ale opakovatelný rozdíl.
- **`near` u B** (`K1DRAW` bez aktualizací) je stejný jako A (29,65, main 20,76). Zisk tedy přichází z **přeskočení aktualizací** (`_process`), ne z pouhé kresby, což odpovídá PC diagnostice (0,46 ms `_process` vs 0,17 ms `_draw`).
- **`cab`:** P50/P95 rozdíly (C −0,3/−0,5; D −0,3/+0,4) jsou v rozptylu a `main` je u A vyšší i proti B a A-B2B, které kouř nemění (A 20,20; B 19,58; A-B2B 19,57). `cab` proto jako důkaz nepoužívám; rozdíl nelze připsat `K1`.
- **C vs D:** na G73 není měřitelný rozdíl (near P95 29,09 vs 28,68; P50 24,76 vs 24,89). Cenu obnovy D by ukázal až switch diag s ramenem D; ten se neměřil.

### 4.2 Aktivita a čítače

Všechny scénářové případy `ok:true` (S5 validace: obydlené domky, vznik páry, ujetá vzdálenost). `fixture_stats.houses = 12`; fixtura obydluje všechny domky, jinak selže. Ujetá vzdálenost lokomotiv 2 752,7–2 752,8 jednotek v každém pohledu. Vzniklé obláčky 134–142 na pohled (85–91 komíny + 48–51 lokomotivy).

| Rameno | Pohled | smoke drawn/skipped | smoke_born | landscape_prepare prepared/skipped |
|---|---|---|---:|---|
| A | map | 337–340 / 0 | 135–136 | 10–11 / 0 |
| A | near | 312–314 / 0 | 138 | 0 / 315–317 |
| A | cab | 283–286 / 0 | 137–139 | 0 / 0 |
| B | map | 340–343 / 0 | 136–138 | 7–10 / 0 |
| B | near | 0 / **310–314** | 140–142 | 0 / 313–317 |
| B | cab | 0 / **284–286** | 139–140 | 0 / 0 |
| C, D | map | 334–343 / 0 | 135–137 | 5–14 / 0 |
| C, D | near | 0 / 0 | **0** | 0 / 317–321 |
| C, D | cab | 0 / 0 | **0** | 0 / 0 |
| A-B2B | near | 310–313 / 0 | 137–140 | **0 / 0** |
| A-B2B | cab | 285–286 / 0 | 138–140 | **13–21 / 0** |

- `K1DRAW` se opravdu projeví: ve 3D je `skipped` 284–314 a `drawn` 0. U C/D je `drawn` i `skipped` nula, protože se vypnutými aktualizacemi nevzniká `queue_redraw`; ve 3D se nerodí žádný obláček (`smoke_born = 0`), přesně jak validace vyžaduje.
- `landscape_prepare` v `near` běží každý snímek okna (315–321 přeskočených průchodů za 8 s), v `cab` je fronta prázdná.

## 5. Krajina (B2-B): S4 a týž svět bez `B2B`

Příkazy (plná sada 11 pohledů, `-FrameGuard off`):

```powershell
.\tools\experiment-3d-android.ps1 -Device <G73 serial> -KeepInstalled -Fixture stress -Scenario S4 `
    -PerfFixes 'O1+O2+B1A+B1B+B1C+B1D+B2B' -FrameGuard off -TimeoutSeconds 900 -SwitchDiag
.\tools\experiment-3d-android.ps1 -Device <G73 serial> -KeepInstalled -Apk $apk -ReuseInstalled -Fixture stress -Scenario S4 `
    -PerfFixes 'O1+O2+B1A+B1B+B1C+B1D' -FrameGuard off -TimeoutSeconds 900
```

### 5.1 Plynulost (průměr 2 běhů, ms)

| Pohled | A P50 | B P50 | ΔP50 | A P95 | B P95 | ΔP95 | A main | B main | Δmain |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| map (2D) | 53,07 | 53,62 | +0,55 | 61,86 | 60,09 | −1,77 | 45,31 | 45,43 | +0,12 |
| parking | 30,10 | 29,72 | −0,38 | 34,04 | 34,02 | −0,02 | 24,85 | 24,65 | −0,20 |
| depot | 31,33 | 31,60 | +0,27 | 36,72 | 37,05 | +0,33 | 25,23 | 25,38 | +0,15 |
| near | 31,64 | 31,42 | −0,22 | 36,00 | 36,89 | +0,89 | 24,69 | 24,65 | −0,04 |
| cab | 33,41 | 33,91 | +0,50 | 39,57 | 39,56 | −0,01 | 25,10 | 25,03 | −0,07 |
| driver | 35,10 | 35,71 | +0,61 | 41,08 | 40,98 | −0,10 | 25,80 | 25,51 | −0,29 |
| crowd | 32,01 | 31,68 | −0,33 | 38,36 | 37,48 | −0,88 | 25,46 | 25,34 | −0,12 |
| crowd_2d | 43,46 | 42,68 | −0,78 | 54,47 | 51,92 | −2,55 | 39,38 | 38,34 | −1,04 |
| driver_fog | 30,41 | 30,95 | +0,54 | 41,57 | 39,38 | −2,19 | 22,71 | 21,94 | −0,77 |
| plots_overview | 31,50 | 30,64 | −0,86 | 36,47 | 35,97 | −0,50 | 25,14 | 24,69 | −0,45 |
| boats_overview | 31,90 | 31,40 | −0,50 | 36,65 | 36,73 | +0,08 | 25,01 | 24,94 | −0,07 |

Rozptyl mezi běhy téhož ramene je u P50 0,5–1,5 ms (např. `map` A 52,32–53,83; `near` A 31,12–32,17), u P95 1–5,7 ms (`crowd_2d`, `driver_fog`). Všechny rozdíly A→B jsou uvnitř tohoto rozptylu; žádný pohled se systematicky nezlepšil ani nezhoršil.

`map` je v S4 kolem 53 ms P50 (main 45,3) ve všech čtyřech bězích – to je vlastnost večerního S4 (lampy, zahrady, hřiště, lodi), ne náhodný šum ani vliv `B2B`; se `S5`/`stress` mapou to není srovnatelné.

### 5.2 Čítače a proč se rozdíl v okně neprojeví

| Běh | Co ukazuje `landscape_prepare` |
|---|---|
| A (`B2B` on) | `parking` 0/276, `driver_fog` 0/613 přeskočených průchodů; ostatní pohledy 0/0 (fronta prázdná už na začátku okna) |
| B (`B2B` off) | `near` 3/0, `cab` 21/0, `driver` 23/0, `crowd` 7/0, `driver_fog` 28/0, `plots_overview` 9/0; `crowd_2d` 186/0 (2D), `boats_overview` 0–4/0 |

`B2B` mechanicky funguje: ve 3D se příprava přeskočí (stovky průchodů) a ve 2D běží. **V měřeném okně se ale práce s `B2B` off téměř neprojeví**, protože warmup (2 s) běží už v cílovém režimu a frontu stihne vyprázdnit; v okně zbyde 3–28 průchodů (každý max. 1,5 ms, tj. řádově jednotky až desítky ms na celé 8s okno). S `B2B` on fronta zůstává zmrazená a v okně se jen počítá `skipped`; do 2D se doběhne po návratu (stejné rozpočty); první snímek po návratu může být po rozpracované frontě delší (PC: ~+13 až +23 ms, viz landscape-atlas.md 2.2), což tento harness na G73 neměřil.

Totéž potvrzuje týž svět S5 bez `B2B` (A-B2B): near P50 25,21 vs A 24,91, P95 29,57 vs 29,57, main 20,82 vs 20,76; v okně jen `cab` 13–21 průchodů. **Přetečení přípravy z warmupu do měřeného okna, které VI-B2-B vidělo na A7 (0,40–1,71 ms/f), se na G73 nereprodukuje.**

## 6. Produkční konfigurace

### 6.1 `tablet` (výchozí profil), frame guard `on`/`off`

| Pohled | stress `on` P50/P95/P99 | stress `off` P50/P95/P99 | regular `on` P50/P95/P99 | main (on) | 3D rozlišení |
|---|---|---|---|---|---|
| 2d | 23,04 / 30,04 / 48,80 | 22,74 / 28,98 / 43,19 | 17,05 / 23,16 / 29,91 | 17,8 | 2000×900 |
| overview | 24,70 / 30,78 / 41,82 | 24,93 / 30,22 / 45,87 | 23,36 / 28,89 / 37,10 | 18,8 | 2400×1080 |
| cab | 25,31 / 30,87 / 50,29 | 25,20 / 30,74 / 48,41 | 22,53 / 29,17 / 45,33 | 19,2 | 2400×1080 |
| driver | 25,61 / 30,80 / 43,12 | 25,40 / 30,43 / 42,85 | 21,79 / 27,74 / 31,85 | 19,0 | 2000×900 |
| bus | 25,20 / 28,45 / 40,00 | 25,25 / 28,36 / 40,30 | 18,19 / 25,70 / 30,53 | 20,0 | 2000×900 |
| 2d_pan | **39,94 / 48,63** / 64,85 | **38,95 / 46,87** / 60,38 | **33,17 / 40,57** / 54,87 | 36,6 | 2000×900 |
| overview_pan | 27,11 / **33,84** / 48,44 | 27,27 / 33,29 / 46,99 | 26,10 / **34,42** / 45,07 | 17,2 | 2000×900 |

- Profil `tablet` frame guard **nepoužívá** (případy nemají `guard`), proto jsou rozlišení i časy `on`/`off` stejné; oba stress běhy mají totožné `viewport_3d`, takže jde o platné srovnání se stejnými pixely.
- **Limit P95 ≤ 33,3 ms:** standardní pohledy ho plní (stress ≤ 30,9; regular ≤ 29,2). **Nad limitem jsou 2D pany** – `2d_pan` stress 48,6 / regular 40,6 a `overview_pan` regular 34,4 (stress 33,8). Je to 2D posun kamery, který nutí překreslovat celou mapu; na G73 je `main_update` u `2d_pan` 36,6 ms (stress) / 30,3 ms (regular). Není to regrese VI-B2 (v A/B je stejný), ale je to reálná cena 2D posunu mapy na tomto telefonu.

### 6.2 `gameplay` (živý stress, frame guard `on`, dvakrát)

| Pohled | P50 | P95 | P99 | main | max | 3D rozlišení (guard) |
|---|---:|---:|---:|---:|---:|---|
| map | 19,81 | 28,12 | 32,84 | 15,3 | 91,4 | 2000×900 (0) |
| parking | 23,35 | 27,06 | 32,90 | 20,0 | 64,0 | 2000×900 (0) |
| depot | 23,93 | 27,80 | 39,40 | 20,0 | 72,3 | 2000×900 (0) |
| near | 24,23 | 27,98 | 37,41 | 19,8 | 60,8 | 2000×900 (0) |
| cab | 25,37 | **37,15** | 49,01 | 20,0 | 78,0 | 2040×918 (1) |
| driver | 25,10 | 30,92 | 43,96 | 19,7 | 70,1 | 1700×765 (1) |
| driver_fog | 25,51 | 30,37 | 34,83 | 19,6 | 78,0 | 1445×650 (1) |

Druhý běh (se switch diag) dal `cab` 25,60 / 38,40 a ostatní do 30,4 ms. **`cab` na G73 překračuje limit i se zapnutou pojistkou** (level 1 snižuje 2400×1080 na 2040×918). Guard naopak stáhl `driver` a `driver_fog` na 85 %.

### 6.3 Nejhorší snímky

- `tablet`: nejhorší snímek 59–96 ms, téměř vždy **první snímek měřicího okna** (`seconds ≈ 0`), s `main_update` 20–90 ms – jednorázový vstupní stall, ne trvalý stav. P99 40–65 ms (2d_pan), jinde 30–50 ms.
- `gameplay`: `map` 91,4 ms v 0,35 s (`main` 85,7 ms), `cab` 78,0 ms ve 2,90 s, ostatní 60–78 ms (main 17–34 ms). Jsou to ojedinělé snímky; P95 zůstává rozhodující.

## 7. Přepnutí 2D/3D a paměť

`-SwitchDiag` (3 teplé cykly + studený vstup), dva běhy:

| Běh | Studený 2D→3D `set_mode` / 1. snímek / build | Teplý 2D→3D `set_mode` / 1. snímek | Teplý 3D→2D `set_mode` / 1. snímek |
|---|---|---|---|
| S4 (11 pohledů, večer) | 966,0 / 1182,6 / 951,1 ms | 83,9/615,2; 16,8/90,3; 18,2/73,6 ms | 12,1/116,8; 8,3/94,2; 8,4/90,3 ms |
| stress `gameplay` | 805,6 / 906,2 / 790,2 ms | 21,0/475,9; 17,2/80,4; 16,0/70,2 ms | 75,0/146,0; 7,8/60,3; 7,8/101,7 ms |

První teplý cyklus obsahuje kompilaci shaderů (476–615 ms), další už 70–90 ms první snímek. `set_mode` je 16–21 ms do 3D a 8–12 ms do 2D (první 3D→2D cyklus 75 ms). V tehdejší konfiguraci s `B2B` (archiv, ne skutečná produkce) zůstává počet živých obláčků při návratu do 2D stejný (19→19, 11→11, 6→6). Pro profil `tablet` se switch diag nespustil (druhý spawn se nepodařilo nastartovat), takže tabletový vzorek chybí.

Paměť (scénářové běhy, okraj okna):

- Video paměť S4: `map` 111,8→112,2 MB, ostatní 3D 150,1–156,5 MB; mezi začátkem a koncem okna +0,2–0,6 MB. S5 (rameno A, starší běh): `map` 129,7→130,4, `near` 139,2→139,6, `cab` 145,2→145,5 MB.
- Proces (`dumpsys meminfo`, S5 A): PSS 527 MB (`map`, graphics 253 MB), 578 MB (`near`, 266 MB), 603 MB (`cab`, 286 MB). PSS roste mezi pohledy, protože každý pohled staví nový svět; neprokazuje to únik, ale ani návrat paměti OS mezi případy.
- `memory_static_bytes` je na Androidu 0 (monitor není dostupný), proto se nevyhodnocuje.

## 8. Závěr

1. **Kouř (B2-A):** na G73 je zisk z `K1DRAW+K1UPD` (C) a `K1DRAW+K1UPD+K1REBUILD` (D) malý, ale u `near` opakovatelný: P95 −0,5 ms (C) až −0,9 ms (D) a `main` −0,3 ms, přičemž oba běhy C/D leží pod oba běhy A. `K1DRAW` samotné (B) se neprojeví. `cab` a P50 jsou v rozptylu. C a D se na G73 neliší. Rozhodnutí C vs D zůstává na PC/vizuální kontrole (D stojí ~0,5–1,3 ms při návratu na PC) a na A7, která se neměřila.
2. **Krajina (B2-B, později zamítnuto):** `B2B` na G73 prokazatelně přeskočí stovky přípravných průchodů ve 3D (S4 `parking` 276, `driver_fog` 613; S5 `near` 315–321 za 8 s), ale **v měřeném okně nemá měřitelný vliv na P50/P95** – frontu vyprázdní 2s warmup, který běží v cílovém režimu. Přínos je v době přepnutí a v doběhu po návratu do 2D, což tento harness neměří; na G73 se přetečení z A7 nereprodukuje. Proti produkci tedy `B2B` na G73 neškodí (rozdíly v rozptylu) a mechanicky funguje.
3. **Produkce:** limit P95 ≤ 33,3 ms plní všechny standardní pohledy `tablet` (stress ≤ 30,9; regular ≤ 29,2) i `gameplay` kromě `cab` (37,2–38,4). Nad limitem jsou 2D pany (`2d_pan` 40,6–48,6, `overview_pan` 33,8–34,4) a `gameplay` `cab`. To nejsou regrese VI-B2, ale otevřená místa pro další práci na G73.
4. **Přepnutí:** teplý vstup do 3D 16–21 ms `set_mode` a 70–90 ms první snímek, návrat do 2D 8–12 ms a 60–117 ms první snímek; studený vstup staví 3D ~0,8–1,0 s. Paměť je stabilní v rámci okna.

**Nic z toho nenutí měnit produkci:** rozdíly plynulosti jsou z větší části v rozptylu; jediný opakovatelný přínos je `near` P95 u C/D. O zavedení `K1*` a o volbě C/D má rozhodnout vedoucí/uživatel s ohledem na A7 a vizuální arch.

## 9. Rizika a neověřené body

- **Galaxy Tab A7 nebyl připojen** – tabletový limit P95 ≤ 40 ms, chování `B2B` na CPU-bound zařízení a dopad `K1*` na A7 zůstávají neověřené. To je hlavní otevřený bod zadání.
- **Start/end aktivita není v logu** (limit 1024 B). Obydlené domky (12) dokládá `fixture_stats` a fixtura, počet živých obláčků na konci se nevykazuje; `ok:true` pokrývá validaci.
- **S4-A1 metadata** mají uříznuté `viewport`, `vsync`, `warmup` (switch diag); měření, čítače ani switch data to neovlivní. Ostatní běhy mají metadata kompletní.
- **Chybí přímé µs měření funkcí** (`CpuProbe` odstraněn); cena je doložená jen čítači a rozdíly snímků, ne odhadem.
- **Vsync 60 Hz** může skrýt úsporu < 1 snímek v P50/P95; proto uvádím `main_update` zvlášť.
- **Switch diag** má jeden vzorek na profil; tabletový vzorek chybí. `K1REBUILD` se ve switch diag neměřil, cena D na G73 je neověřená.
- **Warmup 2 s** běží v cílovém režimu, takže harness podhodnocuje přínos `B2B` v okamžiku přepnutí; to je limit metody, ne závěr o chování hry.
- **Teplota:** měřena jen baterie (28–33 °C), ne CPU/GPU; throttling se neprojevil, ale není vyloučený.
- **První běh S5** (před rozdělením aktivity) a **první C1** (před rozdělením metadat) selhaly na uříznutém logu a nejsou v JSONu; první S5 měl `map` 22,47 / `near` 25,30 / `cab` 26,59 P50 a `near` P95 29,70, tedy v souladu s pozdějšími běhy.
- **Testy:** změny jsou jen v benchmarkových souborech `experiments/` a `tools/`; `tests/run.ps1 -Suite view` proběhla (2096 kontrol, 0 selhání) a `godot --headless --import` je čistý. `scripts/` se neměnilo, proto se nespouštěl `Full`.

## 10. Příkazy (shrnutí)

```powershell
$adb = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
& $adb devices -l                                   # jen <G73 serial> (G73), A7 nepřipojen
& $adb -s <G73 serial> shell getprop ro.product.model # moto g73 5G
& $adb -s <G73 serial> shell dumpsys battery          # teplota před/po běhu

$base = 'O1+O2+B1A+B1B+B1C+B1D+B2B'
$common = @{ Device='<G73 serial>'; KeepInstalled=$true; Fixture='stress'; FrameGuard='off'; TimeoutSeconds=600 }
# S5 ramena (jedno APK; první běh sestaví a nainstaluje, další -Apk/-ReuseInstalled)
.\tools\experiment-3d-android.ps1 @common -Scenario S5 -PeopleViews map,near,cab -PerfFixes $base
.\tools\experiment-3d-android.ps1 @common -Scenario S5 -PeopleViews map,near,cab -PerfFixes "$base+K1DRAW"
.\tools\experiment-3d-android.ps1 @common -Scenario S5 -PeopleViews map,near,cab -PerfFixes "$base+K1DRAW+K1UPD"
.\tools\experiment-3d-android.ps1 @common -Scenario S5 -PeopleViews map,near,cab -PerfFixes "$base+K1DRAW+K1UPD+K1REBUILD"
.\tools\experiment-3d-android.ps1 @common -Scenario S5 -PeopleViews map,near,cab -PerfFixes 'O1+O2+B1A+B1B+B1C+B1D'
# S4 B2B A/B (plná sada, 900 s)
.\tools\experiment-3d-android.ps1 -Device <G73 serial> -KeepInstalled -Fixture stress -Scenario S4 -PerfFixes $base -FrameGuard off -SwitchDiag -TimeoutSeconds 900
.\tools\experiment-3d-android.ps1 -Device <G73 serial> -KeepInstalled -Apk $apk -ReuseInstalled -Fixture stress -Scenario S4 -PerfFixes 'O1+O2+B1A+B1B+B1C+B1D' -FrameGuard off -TimeoutSeconds 900
# produkce
.\tools\experiment-3d-android.ps1 -Device <G73 serial> -KeepInstalled -Fixture stress -TimeoutSeconds 900
.\tools\experiment-3d-android.ps1 -Device <G73 serial> -KeepInstalled -Fixture stress -FrameGuard off -TimeoutSeconds 900
.\tools\experiment-3d-android.ps1 -Device <G73 serial> -KeepInstalled -Fixture regular -TimeoutSeconds 900
.\tools\experiment-3d-android.ps1 -Device <G73 serial> -KeepInstalled -Fixture stress -Profile gameplay -TimeoutSeconds 900
```

Výsledkové adresáře jsou v `%TEMP%\vlacky-tablet-3d-*`, APK v `%TEMP%\vlacky-tablet-3d-*\view3d.apk`; do repozitáře jde jen JSON a tento report. Benchmark zůstal v telefonu nainstalovaný, normální hra se neměnila.

## 11. Zdroje

- [maintenance-vi-b2-smoke.md](maintenance-vi-b2-smoke.md), [maintenance-vi-b2-landscape-atlas.md](maintenance-vi-b2-landscape-atlas.md)
- [maintenance-vi-b1-final-a7.md](maintenance-vi-b1-final-a7.md), [maintenance-vi-b1-benchmarks.md](maintenance-vi-b1-benchmarks.md)
- [benchmarks/maintenance-vi-b2-mobile-g73-2026-12-09.json](benchmarks/maintenance-vi-b2-mobile-g73-2026-12-09.json)
