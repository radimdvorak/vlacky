# Maintenance VI-B1: finální A7 ABBA s pevným rozlišením

- **Datum:** 2026-12-09
- **Výchozí revize:** `edf3947` (`maintenance/vi-b1-rendering-optimization`)
- **Harness:** `6c17914` (`bench(view3d): add frame guard switch and window-edge memory`)
- **Stav:** harness hotový a ověřený na PC; **A7 nebyl připojen**, na Androidu se nic nespouštělo.
- **Navazuje na:** [maintenance-vi-b1-a7-confirm.md](maintenance-vi-b1-a7-confirm.md) (guard v `near` stáhl A na 1088×653, B běžel na 1280×768) a [maintenance-vi-b1-results.md](maintenance-vi-b1-results.md).

## 1. Co se měří

Finální ABBA na Galaxy Tab A7 porovnává stejné rozlišení v obou ramenech:

- **A:** `-PerfFixes O1+O2`
- **B:** `-PerfFixes O1+O2+B1A+B1B+B1C+B1D`
- **Scénář:** `-Fixture regular -Scenario S2 -PeopleViews map,near`, 8 s na pohled.
- **Pořadí:** A1, B1, B2, A2; mezi běhy **20 s cooldown**.
- **Dvě série:**
  1. `-FrameGuard off` v obou ramenech – pevné 3D rozlišení, kauzální srovnání B1.
  2. `-FrameGuard on` (produkce, lze vynechat, protože `on` je výchozí) – druhá série pro chování produkce a paměť za skutečné pojistky.

Bez přepínače zůstává guard zapnutý; `off` je jen diagnostika konkrétního běhu. Do `scripts/` se nesahalo, používá se existující `frame_guard_enabled` v `scripts/view3d/view_mode.gd`.

## 2. Co harness zapisuje

- PC: `--frame-guard=on|off`; Android request: `frame_guard: "on"|"off"`.
- Report: `frame_guard` na začátku, u každého případu `guard_level`, `render_size` a `render_scale`.
- Scénářový `BENCH_3D_ACTIVITY` řádek nese `frame_guard`, `guard_level`, `render_size`, `render_scale` a paměť:
  - `video_memory_start_bytes` a `video_memory_bytes` (konec okna) – `RenderingServer` video paměť,
  - `memory_static_start_bytes` a `memory_static_end_bytes` – `Performance.MEMORY_STATIC`.
- Paměť se čte **jen na začátku a na konci měřicího okna**, žádná per-frame práce.
- PowerShell obou skriptů ověří, že report/aktivita skutečně běžely s požadovaným guardem; při `off` navíc vyžaduje `guard_level == 0` a zadaný `RenderScale`. Neshoda = `throw`.
- Řádek `BENCH_3D_ACTIVITY` měl na PC v S2 (`map`, `near`) nejvýše **863 B** včetně prefixu, tedy pod limitem 1024 B. Plný report zůstává v JSONu.

## 3. Příkazy pro A7

Předpoklady: A7 `R9TR30LB53J` (`SM-T500`, 1280×768), jen SDK `adb.exe`, balíček `cz.vlacky.hra.benchmark`, vždy `-KeepInstalled` a `-Device`. APK se sestaví jednou a další běhy ho použijí přes `-Apk` + `-ReuseInstalled`. Family Link a `user://` se nemění.

```powershell
$ErrorActionPreference = 'Stop'
$adb = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
$dev = 'R9TR30LB53J'
& $adb devices                      # ověřit, že je připravené právě A7
$root = Join-Path $env:TEMP 'vlacky-vi-b1-final-a7'
New-Item -ItemType Directory -Force -Path $root | Out-Null

$common = @{
    Device = $dev
    KeepInstalled = $true
    Fixture = 'regular'
    Scenario = 'S2'
    PeopleViews = @('map', 'near')
    TimeoutSeconds = 900
}
$steps = @(
    [pscustomobject]@{ Label='A1';    Series='off'; Arm='A'; Fixes='O1+O2' },
    [pscustomobject]@{ Label='B1';    Series='off'; Arm='B'; Fixes='O1+O2+B1A+B1B+B1C+B1D' },
    [pscustomobject]@{ Label='B2';    Series='off'; Arm='B'; Fixes='O1+O2+B1A+B1B+B1C+B1D' },
    [pscustomobject]@{ Label='A2';    Series='off'; Arm='A'; Fixes='O1+O2' },
    [pscustomobject]@{ Label='A1-on'; Series='on';  Arm='A'; Fixes='O1+O2' },
    [pscustomobject]@{ Label='B1-on'; Series='on';  Arm='B'; Fixes='O1+O2+B1A+B1B+B1C+B1D' },
    [pscustomobject]@{ Label='B2-on'; Series='on';  Arm='B'; Fixes='O1+O2+B1A+B1B+B1C+B1D' },
    [pscustomobject]@{ Label='A2-on'; Series='on';  Arm='A'; Fixes='O1+O2' }
)

$runs = @()
$apk = ''
foreach ($step in $steps) {
    $log = Join-Path $root ("run-{0}.log" -f $step.Label)
    if (-not $apk) {
        # První běh sestaví APK a nainstaluje ho přes stávající instalaci.
        $out = .\tools\experiment-3d-android.ps1 @common -PerfFixes $step.Fixes -FrameGuard $step.Series
    } else {
        $out = .\tools\experiment-3d-android.ps1 @common -Apk $apk -ReuseInstalled -PerfFixes $step.Fixes -FrameGuard $step.Series
    }
    $out | Tee-Object -FilePath $log | Out-Null
    $resultsLine = @($out | Where-Object { $_ -like 'Results: *' })[-1]
    $resultsDir = if ($resultsLine) { ($resultsLine -replace '^Results: ', '').Trim() } else { '' }
    if (-not $resultsDir) { throw "Běh $($step.Label) nevydal Results: $log" }
    $apkLine = @($out | Where-Object { $_ -like 'Reusable APK: *' })[-1]
    if ($apkLine) { $apk = ($apkLine -replace '^Reusable APK: ', '').Trim() }
    $runs += [pscustomobject]@{ Label=$step.Label; Series=$step.Series; Arm=$step.Arm; Fixes=$step.Fixes; Results=$resultsDir }
    Start-Sleep -Seconds 20
}
$runs | ConvertTo-Json | Set-Content (Join-Path $root 'runs.json') -Encoding UTF8
```

Teplotu před každým během lze zapsat pro pozdější kontrolu:

```powershell
& $adb -s $dev shell dumpsys battery | Select-String 'temperature'
```

## 4. Čtení JSONu

Každý běh má ve svém `Results:` adresáři `results.json`. Pro jeden scénář je to pole s jedním záznamem; `results` obsahuje případy (`map`, `near`) a `activity` stejné případy s guardem a pamětí. V nové relaci načti seznam běhů z `runs.json`:

```powershell
$root = Join-Path $env:TEMP 'vlacky-vi-b1-final-a7'
$runs = Get-Content -LiteralPath (Join-Path $root 'runs.json') -Raw -Encoding UTF8 | ConvertFrom-Json

function Get-RunRows($run) {
    foreach ($mode in @('map','near')) {
        $entry = @(Get-Content -LiteralPath (Join-Path $run.Results 'results.json') -Raw -Encoding UTF8 | ConvertFrom-Json)[0]
        $case  = @($entry.results  | Where-Object mode -eq $mode)[0]
        $state = @($entry.activity | Where-Object mode -eq $mode)[0]
        [pscustomobject]@{
            Run=$run.Label; Series=$run.Series; Arm=$run.Arm; Mode=$mode
            P50=[double]$case.p50_ms; P95=[double]$case.p95_ms; P99=[double]$case.p99_ms
            Mean=[double]$case.mean_ms; Main=[double]$case.mean_main_update_ms
            Guard=$state.frame_guard; Level=$state.guard_level
            Size=($state.render_size -join 'x'); Scale=[double]$state.render_scale
            VideoStart=[int64]$state.video_memory_start_bytes; VideoEnd=[int64]$state.video_memory_bytes
            StaticStart=[int64]$state.memory_static_start_bytes; StaticEnd=[int64]$state.memory_static_end_bytes
        }
    }
}
$rows = foreach ($run in $runs) { Get-RunRows $run }
$rows | Format-Table Run, Mode, Guard, Level, Size, Scale, P50, P95, P99, Mean, Main -AutoSize
```

- **P50/P95/P99** jsou percentily snímků daného běhu. **Mean** je aritmetický průměr snímků a **Main** je `mean_main_update_ms`.
- ABBA hodnota ramene = aritmetický průměr dvou běhů (A1/A2, B1/B2), stejně jako v předchozích výsledcích; uváděj i rozpětí [min–max]. Nesčítej snímky z různých běhů, Android `results.json` per-frame vzorky neobsahuje.
- Paměť čti jako start → konec okna; rozdíl je `End - Start`. Video paměť může po změně rozlišení klesnout se zpožděním, ber ji jako orientační.

Souhrn ramen a kontrola guardu:

```powershell
$summary = $rows | Group-Object Series, Arm, Mode | ForEach-Object {
    $g = $_.Group
    [pscustomobject]@{
        Series=$g[0].Series; Arm=$g[0].Arm; View=$g[0].Mode; Runs=$g.Count
        P50=[math]::Round(($g.P50 | Measure-Object -Average).Average, 2)
        P95=[math]::Round(($g.P95 | Measure-Object -Average).Average, 2)
        P99=[math]::Round(($g.P99 | Measure-Object -Average).Average, 2)
        Mean=[math]::Round(($g.Mean | Measure-Object -Average).Average, 2)
        Main=[math]::Round(($g.Main | Measure-Object -Average).Average, 2)
        VideoEndMB=[math]::Round(($g.VideoEnd | Measure-Object -Average).Average / 1MB, 1)
        StaticEndMB=[math]::Round(($g.StaticEnd | Measure-Object -Average).Average / 1MB, 1)
    }
}
$summary | Sort-Object Series, View, Arm | Format-Table -AutoSize

$rows | Select-Object Run, Mode, Guard, Level, Size,
    @{n='VideoEndMB';e={[math]::Round($_.VideoEnd/1MB,1)}},
    @{n='VideoDeltaMB';e={[math]::Round(($_.VideoEnd-$_.VideoStart)/1MB,1)}},
    @{n='StaticEndMB';e={[math]::Round($_.StaticEnd/1MB,1)}},
    @{n='StaticDeltaMB';e={[math]::Round(($_.StaticEnd-$_.StaticStart)/1MB,1)}} |
    Format-Table -AutoSize

$bad = $rows | Where-Object { $_.Series -eq 'off' -and ($_.Guard -ne 'off' -or $_.Level -ne 0 -or $_.Scale -ne 1.0) }
if ($bad) { throw 'Off série neběžela s vypnutým guardem a scale 1.0.' }
foreach ($mode in @('map','near')) {
    $sizes = @($rows | Where-Object { $_.Series -eq 'off' -and $_.Mode -eq $mode } | Select-Object -ExpandProperty Size -Unique)
    if ($sizes.Count -ne 1) { throw "Rozlišení $mode se v off sérii liší: $($sizes -join ', ')" }
}
```

## 5. Co zapsat do výsledků

- Tabulku po pohledech: A a B P50/P95/P99/průměr/`main`, rozdíl B − A, `guard_level` a `render_size`.
- Kontrolu: v `off` sérii musí být u všech případů `frame_guard = off`, `guard_level = 0`, `render_scale = 1.0` a stejné `render_size` mezi A a B pro daný pohled. Jinak srovnání není platné.
- Paměť: start/konec a rozdíl pro `video_memory_bytes` i `memory_static_end_bytes`; uváděj ji až u stejného rozlišení.
- Produkční série `on`: guard může legitimně změnit `render_size` (např. 1280×768 → 1088×653); je to produkční chování, ne chyba. Pro kauzální efekt B1 použij `off` sérii.
- Pokud se `off` série na některém pohledu liší rozlišením, běh zopakuj; neporovnávej různá rozlišení.

## 6. Ověření a otevřené body

- **PC ověřeno:** `-Benchmark -Fixture regular -Scenario S2 -PeopleViews map,near -PerfFixes O1+O2 -FrameGuard off -Uncapped` a stejný běh s `O1+O2+B1A+B1B+B1C+B1D`. Oba zapsaly `frame_guard: "off"`, `guard_level: 0`, `render_scale: 1.0`, `render_size: [1280,720]` a paměťová pole. Krátký běh bez `-FrameGuard` zapsal `frame_guard: "on"`.
- **Testy:** `tests/run.ps1 -Suite view` – 2079 kontrol, 0 selhání. Existující test `view_test.gd` ověřuje, že vypnutý guard nemění render factor ani při `level = 2`; PC guard v běhu nezasáhl (`guard_level: 0` i v produkci), takže PC neprokazuje zásah pojistky, jen přepínač a report.
- **A7 neověřeno:** zařízení nebylo připojené, neběžel žádný `adb` příkaz ani instalace. Oba PowerShell skripty jsou syntakticky zkontrolované (`Parser::ParseFile`), cesta přes PC je ověřená.
- **Otevřené riziko:** `off` série musí mít stejné `render_size` mezi A a B; pokud se na A7 projeví still-sharpening nebo jiná změna faktoru, běh se musí zopakovat nebo se to musí uvést jako omezení. Řádek `BENCH_3D_ACTIVITY` je pod limitem jen s rezervou ~160 B; při dalších polích zkontroluj délku znovu.
