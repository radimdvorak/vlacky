# Diagnostika silničního náhledu

[Výsledky měření na Galaxy Tab A7](../../work/building-aids.md#rozpad-silničního-náhledu-na-galaxy-tab-a7)

## Scénáře

Sonda používá syntetický svět `stress` s 32 jedoucími auty a 5 vlaky, běžné časování a zoom 0,8. Ve výřezu 1280 × 768 opakuje vodorovný tah s mírným zvlněním a zrušením. Během volných snímků ověřuje, že auta i vlaky opravdu pokračují v jízdě.

- `road_off` a `road_grid` vedou stejný dotyk kolem stávající sítě se silničními mosty. Pohyb u sítě občas nabídne neplatný návrh. V profilu `valid_blockers` je čas zvýraznění překážky.
- `open_road_off` a `open_road_grid` přesunou kameru mimo síť a opakují dotyk v otevřené krajině. Profil `can_add_features` měří kontrolu objektů podél nového úseku.
- `ab_hide_roads_*` a `ab_skip_preview_*` jsou kontrolní běhy bez kresby silnic nebo bez obnovy odvozených dat náhledu. `ab_pure_idle_stress` měří samotnou běžící scénu.

Čas v `roads_art_railings` měří přípravu zábradlí na CPU. Sonda dělí snímky na přiložení, pohyb, zrušení a volný provoz. Přesný čas GPU se v této sondě neměří.

## Podrobné měření fází

`profiler.patch` je archiv dočasné instrumentace pro herní kód na `1993779`. Aplikuj ho v dočasném checkoutu s tímto commitem. Export poběží v oddělené aplikaci `cz.vlacky.hra.benchmark` s vypnutým ukládáním.

```powershell
# Spusť z kořene repozitáře obsahujícího tento návod.
$patch = (Resolve-Path tools/road_preview_diagnostics/profiler.patch).Path
$probeTree = Join-Path ([IO.Path]::GetTempPath()) "vlacky-road-profile-$([guid]::NewGuid().ToString('N'))"
git worktree add --detach $probeTree 1993779
git -C $probeTree apply --check $patch
git -C $probeTree apply $patch
# Zadej sériové číslo cílového zařízení podle adb devices -l.
& (Join-Path $probeTree 'tools/performance_android.ps1') -Device '<serial>' -KeepInstalled -TimeoutSeconds 300
```

Spouštěcí skript vypíše adresář výstupů v systémovém temp. V něm jsou `results.json`, `profile.json`, `godot.log` a exportované `performance.apk`. Stejné APK lze znovu změřit s parametrem `-Apk <cesta k performance.apk>`. K rozpisu fází slouží `python tools/road_preview_diagnostics/analyze.py <adresář výstupů>`.

## Srovnání herních revizí

Driver `tools/building_aids_benchmark.gd` posílá stejný dotyk do obou revizí při běžném časování. Nahrazuje vstupní scénu pouze v dočasných exportních checkoutech. Počítá platné a neplatné náhledy, ověřuje, že gesto nezačíná ani nekončí na liště, a kontroluje jízdu aut a vlaků. `drag_input_ms_p95` a `drag_frame_ms_p95` zahrnují jen pohyby prstu.

```powershell
# Spusť z kořene experimentu a zadej sériové číslo podle adb devices -l.
$device = '<serial>'
$driver = (Resolve-Path tools/building_aids_benchmark.gd).Path
$runner = (Resolve-Path tools/performance_android.ps1).Path
$experiment = git rev-parse HEAD
$runs = @(
    @{ Revision = '135bcead'; Cases = 9 }
    @{ Revision = $experiment; Cases = 21 }
)
foreach ($run in $runs) {
    $tree = Join-Path ([IO.Path]::GetTempPath()) "vlacky-road-compare-$([guid]::NewGuid().ToString('N'))"
    git worktree add --detach $tree $run.Revision
    if ($LASTEXITCODE -ne 0) { throw 'Nelze připravit měřenou revizi.' }
    Copy-Item -LiteralPath $driver -Destination (Join-Path $tree 'tools/performance_scene.gd') -ErrorAction Stop
    Copy-Item -LiteralPath $runner -Destination (Join-Path $tree 'tools/performance_android.ps1') -ErrorAction Stop
    & (Join-Path $tree 'tools/performance_android.ps1') -Device $device -KeepInstalled -TimeoutSeconds 300 -ExpectedCases $run.Cases
}
```

Původní `main` provede třikrát volný tah u sítě, volný tah mimo síť a volné umístění domu. Experiment navíc změří silniční tah s Mřížkou v obou scénách a umístění domu s Magnetem i s oběma pomůckami. Porovnej stejné scénáře. U Mřížky sleduj také počet neplatných náhledů, protože zarovnání může změnit, které překážky tah potká.

K výsledkům si ulož plný SHA měřené revize (`git -C $tree rev-parse HEAD`), SHA-256 zdrojového souboru driveru a SHA-256 exportovaného `performance.apk` (`Get-FileHash -Algorithm SHA256`). Při opakování přes `-Apk` používej identitu z původního exportu.
