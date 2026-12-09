# Maintenance VI – E5: atribuce nejpomalejších snímků (výsledky)

Stav: **M0 (PC) hotové; M1 (Galaxy Tab A7) čeká na otevření krytu a odemčení tabletu.** Harness je hotový a otestovaný, produkční kód (`scripts/`) beze změny.

## 1. Harness

Jen `experiments/` a `tools/`:

- `experiments/view3d/hitch_recorder.gd`: nové sloupce z rozdílů `CpuProbe` – podsondy `view.environment/boats/payloads/gates/depots/playgrounds/gardens/switches`, `traffic.grid_build`, `traffic.advance`, čítač `traffic.substeps`, delta předaná dopravě, `OBJECT_COUNT`/`OBJECT_NODE_COUNT`, změna `guard`, zbytek `update_ms − Σ pěti hlavních sond`. Recorder ukládá každý pomalý snímek do plochého seznamu `slow` a počítá mediány všech sond z celého okna (ne jen z pomalých snímků). Režie recorderu je v `recorder_us_per_frame`.
- Profil `hitch_gameplay`: běžné realtime měření fixtury `stress` (bez `-WorldFile`), živý provoz, pohledy `near` a `cab`; okno a prahy jsou parametry (`-MeasureSeconds`, `-HitchThreshold`, `-HitchMinorThreshold`, `-HitchViews`). PC i Android.
- `tools/hitch-summary.ps1`: třídy H1/H1n/H2/H3/H4/H5 zvlášť pro primární a následné pomalé snímky, histogram rozestupů, perioda, tři nejhorší snímky s rozpadem, JSON souhrn.

Příkazy:

```powershell
# PC M0 – s recorderem a sondami
tools/experiment-3d.ps1 -Fixture stress -Benchmark -HitchGameplay -HitchThreshold 25 -HitchViews near -HitchSeconds 60

# PC M0 – bez sond (stejný svět a pohled)
tools/experiment-3d.ps1 -Fixture stress -Benchmark -Gameplay -PeopleViews near -MeasureSeconds 60

# souhrn
tools/hitch-summary.ps1 -Path <hitch-near.json> -Out <summary.json>
```

## 2. M0 – PC dry run (RTX 4060, 1280×720)

| Běh | snímky | P50 | P95 | P99 | max | průměr | `main_update` |
|---|---:|---:|---:|---:|---:|---:|---:|
| s recorderem + 15 sondami | 4 398 | 12,99 | 19,53 | 21,81 | 31,29 | 13,64 | 10,83 |
| bez sond | 5 617 | 10,74 | 12,18 | 12,96 | 21,81 | 10,68 | 8,40 |
| **rozdíl (režie)** | −1 219 | +2,25 | **+7,35** | +8,85 | +9,48 | **+2,96** | **+2,43** |

Režie recorderu samotného: **44,1 µs/snímek** (0,044 ms). Zbytek je cena sond v produkčních cestách: `traffic.advance` se volá za každé auto a podkrok (147 974 volání za 60 s), `view.sync` má osm podsond. **M0 tedy neprochází původním cílem posunu < 1 ms**; výsledky M1 jsou atribuce, ne čisté měření plynulosti. To je třeba číst u každého čísla P95.

Vozidla se skutečně rozjela: `car_distance_world` ≈ 100 252, `train_distance_world` ≈ 18 442 (s recorderem); bez sond 99 459 / 18 442. Fixture `stress`: 32 aut, 5 vlaků.

První nález z M0: pomalé snímky nad 25 ms byly téměř výhradně `traffic.process > traffic.advance` (11 z 14; 8 primárních, 3 následné), jeden H4 (čekání/render) a dva H5. Všechny následné pomalé snímky měly 2 podkroky dopravy místo 1. Na PC je to jen ověření řetězu, ne závěr o A7.

## 3. M1 – Galaxy Tab A7 (SM-T500)

**Nedokončeno.** Při prvním pokusu se aplikace ihned pozastavila: tablet byl v dozingu, `dumpsys display` hlásí `coverClosed=true` (zavřený kryt) a displej `OFF`. Adb wake keyeventy ani `svc power stayon true` displej nevzbudí. Po otevření krytu a odemčení se spustí:

```powershell
$godot = (Get-Content (Join-Path $env:LOCALAPPDATA 'Vlacky\android-tools.json') -Raw | ConvertFrom-Json).Godot
tools/experiment-3d-android.ps1 -Godot $godot -Device R9TR30LB53J -KeepInstalled `
  -Fixture stress -Profile hitch_gameplay -FrameGuard off `
  -MeasureSeconds 60 -HitchThreshold 45 -HitchViews both
```

Pak se stáhne `hitch-near.json` a `hitch-cab.json` z temp adresáře a spustí `hitch-summary.ps1`. Teplota baterie před/po: 24,0 °C před (nabíjeno, 100 %). Moto G73 se nepoužívá.

## 4. Pravidla klasifikace (shodná se skriptem)

- **H1**: jedna sonda (nebo její dominující podsonda) tvoří ≥ 60 % přebytku `update_ms` nad mediánem a sama je ≥ 0,5 ms.
- **H1n**: zbytek `update_ms − Σ hlavních sond` tvoří ≥ 60 % přebytku.
- **H2**: rozestup primárních pomalých snímků má jeden bin ≥ 50 % (šířka 5 ms, tolerance ±10 %); jen perioda, ne operace.
- **H3**: `builds > 0` nebo skok `OBJECT_COUNT`/`OBJECT_NODE_COUNT` ≥ 100 při dominantním update.
- **H4**: přebytek `render_ms + before_ms` je větší než přebytek update, nebo se změnil `guard`.
- **H5**: rovnoměrný posun bez dominantní sondy.
- Následný snímek = `prev_slow = 1`; primární = první v řadě. „Catch-up“ = víc podkroků než medián nebo delta dopravy o ≥ 5 ms větší než medián.

## 5. Otevřené hypotézy a co je rozhodne

- **Traffic (`traffic.advance`) vs `view.sync`**: M1 ukáže podíl H1 mezi primárními snímky. Pokud dominuje `traffic.advance`, patří to mimo Maintenance VI (samostatná etapa dopravy).
- **Periodicita**: M1 histogram rozhodne, zda jsou pomalé snímky periodické (H2) nebo rozptýlené. Konkrétní operaci (ModelLOD/LampLighting/Depot/`_refresh_wishes`) určí až navazující sonda nebo A/B.
- **GC/alokace**: H3 podíl a skoky objektů; `memory_static_bytes` na Androidu chybí.
- **Guard**: M1 běží s `-FrameGuard off`, takže H4 je jen render/čekání, ne změna rozlišení. M2 s produkčním guardem by rozlišil, zda guard reaguje na špičky, nebo je způsobuje.
- **2D vs 3D**: M3 (`map`, 2D `stress`) by ukázal, zda je rozptyl i ve 2D; bez něj zůstává otázka, zda jde o CPU simulaci, nebo renderer.
- **Opakování M1**: jeden běh na pohled neoddělí teplotní/kontextový drift; opakování by pomohlo u H5 a u kolísání P95.

## 6. Meze a rizika

- Naměřené hodnoty jsou zatížené režií sond (M0: +2,43 ms `main_update`, +7,35 ms P95 na PC); na A7 bude režie jiná, proto se P95 z M1 neuvádí jako plynulost.
- Teplota, nabíjení a stav krytu ovlivňují A7; teplota se měří před/po.
- Klasifikace je heuristika podle prahu; H1 vs H4 u snímků, kde jsou obě složky velké, je rozhodnutá přebytkem, ne absolutní hodnotou.
- M1 je jeden běh na pohled (podle zadání); Moto G73 se neměří.
