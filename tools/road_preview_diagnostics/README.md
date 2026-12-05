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
