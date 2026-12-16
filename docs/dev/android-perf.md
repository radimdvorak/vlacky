# Měření výkonu na tabletu a telefonu

Pravidla pro agenty (`-KeepInstalled`, `-Device`, P95 limity) jsou v [AGENTS.md](../../AGENTS.md#měření-na-tabletu-a-telefonu-family-link). Tady je postup.

## Zařízení a limity

| Zařízení | Role | Limit P95 celého snímku | Plynulost |
|---|---|---|---|
| Galaxy Tab A7 | Hlavní cíl (tablet, Family Link) | ≤ 40 ms | ≥ 25 FPS |
| Moto G73 5G | Telefon, PowerVR BXM-8-256, měřený přes Tailscale | ≤ 33,3 ms | ≥ 30 FPS |
| PC | Protějšek přes `tools/experiment-3d.ps1` | ≤ 33,3 ms | ≥ 30 FPS |

## Skripty

| Skript | Účel | Parametry |
|---|---|---|
| `tools/performance_android.ps1` | Měření Androidu přes probe APK | `-Device`, `-KeepInstalled`; `-Apk <apk>` přeskočí sestavení; `-TimeoutSeconds` (30–300, výchozí 180); `-ExpectedCases` (1–100, výchozí 15) |
| `tools/experiment-3d-android.ps1` | 3D experiment na Androidu, sdílí balíček benchmarku | `-Device`, `-KeepInstalled` (povinné, jinak skript skončí chybou); `-Fixture demo \| regular \| stress`; `-Profile` (výchozí `tablet`); `-Apk <předchozí.apk> -ReuseInstalled` opakuje běh bez sestavení po ověření SHA-256 nainstalovaného APK (viz „Identita APK“ níže), `-Apk` je pak povinný |
| `tools/experiment-3d.ps1` | 3D experiment na PC | `-Fixture`, `-Benchmark`, `-CpuCost`, `-FixedStep` (jen diagnostika), `-TimeoutSeconds` (30–900, výchozí 180) |

`-ReuseInstalled` existuje jen u 3D experimentu; `performance_android.ps1` a `character-walk-android.ps1` opakují běh přes `-Apk` (balíček aktualizují `adb install -r`, uživatelská data zůstávají).

Chůze postaviček se měří sondou `experiments/view3d/walk_benchmark.gd` přes `tools/character-walk-android.ps1` (`-Device`, `-KeepInstalled`, `-Apk` pro už sestavené APK, `-WalkMode` peče variantu sondy, `-WalkLimit 0|8|16|32` peče výchozí limit animovaných pro segmenty bez vlastního limitu). Realistické limitní měření: `-WalkMode a7l` (24 chodců, scény overhead + chase, segmenty static/shader32/shader16/static po 25 s; výsledky a pasáž „Limit animovaných a realistické měření A7" v [work/character-art-vi.md](../../work/character-art-vi.md)). Izolátor rytmu `_refresh_wishes` (0,4 s): `-WalkMode a7wish` — přesná scéna scale 8 (5+3, `joint_static`), A/B/B/A po 25 s (5 s warmup), B vynechává tělo wishes přes odvozený benchmark Main (`experiments/view3d/wish_probe_main.gd`); per-frame řádky `vlacky-a7wish-*.jsonl` wrapper stáhne k výsledkům, bez screenshotů.

Pro srovnání dvou funkčních revizí použij `-WalkMode a7wish_live`. Ve stejné scéně obnovuje přání v obou 25s segmentech a měří i nejdelší volání `_refresh_wishes`. Běží bez podrobných CPU sond a bez průběžného zápisu snímků. Postup a ověření podmínek jsou v [Maintenance VII-B](../../work/maintenance-vii-b.md).

### Rychlá sonda A7: `hitch_gameplay` (regular, Maintenance VII-A)

Profil běží v reálném čase na generované fixtuře `regular` (bez `-WorldFile`) v aktivním 3D pohledu `near` (pevná kamera) nebo `cab` (pohled z jedoucího vlaku). `-HitchNoProbes` měří plynulost s recorderem a s vypnutými `CpuProbe` i viewportovými časovači. Běh se sondami slouží k atribuci (režie sond na PC +2,4 ms v `main_update`, viz [work/maintenance-vi-e5-results.md](../../work/maintenance-vi-e5-results.md)). `frame` je index včetně warmupu, `wall_ms` čas Unix v ms, `t` konec snímku vůči začátku okna a `frame_ms` interval mezi konci dvou snímků. Časy `viewport_cpu_ms` a `viewport_gpu_ms` poskytuje `RenderingServer.viewport_get_measured_render_time_*`. Hodnota −1 označuje nedostupné nebo vypnuté měření.

```powershell
# čistý baseline, jeden pohled (rychlý), bez screenshotů
tools/experiment-3d-android.ps1 -Fixture regular -Profile hitch_gameplay -Device <id> -KeepInstalled -NoScreenshots `
  -FrameGuard off -MeasureSeconds 60 -HitchThreshold 45 -HitchViews near -HitchNoProbes -HitchWalkLimit 0
# atribuce se sondami: stejný příkaz bez -HitchNoProbes
# opakování bez sestavování: přidej -Apk <view3d.apk z prvního běhu> -ReuseInstalled
tools/hitch-summary.ps1 -Path <hitch-near.json> -Out <summary.json>
```

Jednofaktorové přepínače: `-FrameGuard off` (pevný rozměr), `-HitchViewportScale 0.25–1.0` (fyzický rozměr 3D viewportu přes render factor, násobek původního rozlišení bez herního podílu nadhledu; 1 = herní nastavení, na A7 v nadhledu 80 %; `-RenderScale` pro hitch zakázaný, `scaling_3d_scale` v Compatibility viewport fyzicky nemění), `-HitchShadows off|on` (v přehledovém pohledu na slabé GPU zůstává slunce vypnuté pravidlem krajiny; ověř v cab), `-HitchTrafficOff` (doprava stojí, harness pak nevyžaduje ujetou vzdálenost), `-HitchWalkLimit 0|8|16|32` (sdílený limit animace lidí i zvířat; 0 = bez chůzové animace, produkční výchozí je „off"). Výsledky a `hitch-*.json` končí v `%TEMP%\vlacky-tablet-3d-*`; balíček benchmarku zůstává nainstalovaný.

## Family Link a balíček

- Benchmark `cz.vlacky.hra.benchmark` nech nainstalovaný a aktualizuj přes stávající instalaci. Opakované nové instalace mohou vyvolávat oznámení Family Linku.
- Neodinstalovávej ho bez výslovného pokynu uživatele.
- Oznámení Family Linku ponech zapnutá. Že potlačení při aktualizaci nevyvolá oznámení, je ověřené až po potvrzení na tabletu.
- Stávající chování `tools/performance_android.ps1` beze změny: bez `-KeepInstalled` po skončení benchmark balíček `cz.vlacky.hra.benchmark` odinstaluje (na rozdíl od ostatních měřicích skriptů, kde je `-KeepInstalled` povinné). Agenti vždy předávají `-KeepInstalled` podle [AGENTS.md](../../AGENTS.md#měření-na-tabletu-a-telefonu-family-link).

### Identita APK (`-ReuseInstalled`) a provenience (VIII-E)

- `-ReuseInstalled` ověří identitu nainstalovaného APK proti dodanému `-Apk`: `adb shell pm path cz.vlacky.hra.benchmark` dá cestu k `base.apk`, jeho SHA-256 se přečte přes `adb shell sha256sum`; když to nejde, skript `base.apk` stáhne přes `adb pull` do `%TEMP%\vlacky-*` a hash spočítá lokálně (bez rootu; na Galaxy Tab A7 s Androidem 12 ověřeny obě cesty). Rozhoduje čistá funkce `Get-ApkReuseDecision` (`tools/android-common.ps1`): shodný SHA-256 = bezpečné opakování bez instalace; jiný nebo nenainstalovaný balíček = bezpečná instalace dodaného APK na místo (`adb install --no-incremental -r`, uživatelská data zůstávají) a nové ověření hashe; nejednoznačná identita (selhání `pm path`, nedostupný hash) nebo split APK = odmítnutí s chybou a měření nepokračuje. `versionCode`/`versionName` jsou jen diagnostika, nikdy důkaz. Skript neodinstalovává ani nemaže data (`pm clear` se nepoužívá), `-KeepInstalled` zůstává povinný a při více zařízeních je povinné `-Device`.
- Výsledky benchmarků nesou objekt `provenance` (formát `vlacky-benchmark-provenance/1`): `Status` (`verified`/`unverified`), `Reason`, `Commit`, `Dirty`, `DiffHash`, `StartedAt`, `FinishedAt`, `GodotVersion`, `Launcher` (provenience spouštějícího checkoutu a verze Godotu launcheru), `Configuration`, `Device` (model, Android, ABI, GLES/GPU/renderer, viewport) a `Apk` (SHA-256, package, versionName, versionCode, průběh reuse/install a `Build`). Android skripty (`experiment-3d-android.ps1`, `performance_android.ps1`, `character-walk-android.ps1`) vkládají `provenance` do každé položky `results.json`, `character-variants-android.ps1` do shrnutí (navíc `apk_build`). PC skripty: `experiment-3d.ps1` píše `provenance.json` vedle `pc-frame-comparison.json`, `character-variants-pc.ps1` vkládá `provenance` do shrnutí.
- APK sestavený `tools/android.ps1` dostane vedle sebe build-record sidecar `<apk>.build.json` (`vlacky-apk-build-record/1`) s `ApkSha256`, zdrojovou revizí/dirty stavem a verzí Godotu z doby sestavení. `Get-ApkBuildProvenance` ho přijme jen při shodě SHA-256 s měřeným APK; `New-ApkIdentity` pak nese `Build` se zdrojovou revizí a verzí Godotu APK. Chybějící, nečitelný, neověřený nebo neshodný sidecar znamená `Apk.Build.Status = unverified` s důvodem, `null` zdrojové údaje APK a celkovou provenienci `unverified`; zdrojová revize/verze Godotu APK se nikdy neberou z launcheru. Launcher (např. revize B spouštějící předpřipravené APK z revize A) zůstává odděleně v `Launcher`/`Commit`/`GodotVersion`. Týká se všech cest `-Apk` a `-ReuseInstalled` (`experiment-3d-android.ps1`, `performance_android.ps1`, `character-walk-android.ps1`, `character-variants-android.ps1`).
- Starší výsledky bez `provenance`/`provenance.json` jsou přes `Read-StoredProvenance` (`tools/provenance-common.ps1`) čitelné jako `Status: unknown` s důvodem, nikdy `verified`; chybějící údaje (nedostupný git, zamčený/nečitelný soubor při `DiffHash`, chybějící Godot/APK/zařízení nebo APK build sidecar) jsou `unverified` s neprázdným `Reason`. Testy: `tools/test-benchmark-tools.ps1`.

## Moto G73 přes Tailscale

- Připoj přes `adb connect <ip>:<port>`. Port bezdrátového ladění se mění po každém zapnutí a po restartu; před měřením ho ověř přes `adb devices`.
- Připojuj se jen přes SDK `adb.exe` (`%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`), které používají skripty. Jiná verze adb, například z PATH, při spuštění ukončí jejich server a shodí všechna bezdrátová spojení.
- Telefon musí být odemčený, probuzený a nejlépe na nabíječce. Jinak se uspí a měření selže s „launcher did not start“.
- Při více připojených zařízeních vždy předej `-Device <sériové číslo nebo adresa:port>`, ať se měření nikdy nespustí na jiném zařízení.
- Skripty nikdy nevolají `adb kill-server` ani jiný `adb` z PATH (i `install-android.ps1` vyžaduje SDK adb); jiná verze by shodila běžící bezdrátová spojení jiného měření.
- Na jedno zařízení nesmí běžet dvě měření současně: `tools/adb-lock-common.ps1` drží zámek `%TEMP%\vlacky-adb-lock-<serial>` (sériové číslo s `:` je v názvu souboru nahrazené `_`) s PID, časem vzniku a tokenem. Živý držitel odmítne druhé měření s PID v chybě; mrtvý PID nebo neshodný čas vzniku se pozná jako stale a zámek se převezme. Získání i převzetí stale zámku je atomické: persistentní guard soubor `<lock>.guard` držený výhradně přes `FileShare.None` chrání kontrolu a zápis napříč Windows sessions a lock soubor se publikuje bez přepsání; dva skutečné souběžné procesy ověřuje `tools/test-preflight-tools.ps1`. Zámek získávají a ve `finally` uvolňují `performance_android.ps1`, `experiment-3d-android.ps1`, `character-walk-android.ps1`, `character-variants-android.ps1` (drží celou sérii a token předává potomkům) a `install-android.ps1`.

## Časování měření

- **Skutečný provoz** používá běžné zpracování hry; podle něj se počítá P95 celého snímku.
- **Pevný krok 1/60 s** na vykreslený snímek je jen diagnostika. Jeho FPS neuváděj jako plynulost běžného hraní.
- **Rozložení v čase:** delší měření (zejména A7) rozkládej po časových úsecích; srovnávej snímky nad limitem a předchozí verzi (A/B), ne jen souhrnnou P95.
- Po načtení snímku explicitně rozjeď testovaná vozidla a ověř skutečně ujetou vzdálenost. Stojící auto nic neměří.
- Průměr a ojedinělé dlouhé snímky uváděj zvlášť. P95 není záruka každého snímku.

## Příprava snímku v rozlišení zařízení (nejdřív PC)

Potřebuje-li agent ze zařízení snímek, video nebo jiný výstup v jeho rozlišení, nejdřív scénář, kameru a postup odladí na PC v okně stejného rozlišení (`--resolution`; Moto G73 2400×1080, Galaxy Tab A7 2000×1200) a teprve hotový postup přenese na zařízení, ať je cyklus vývoj → sestavení → testování rychlejší. Nevejde-li se okno na obrazovku, stačí stejný poměr stran. Pravidla podle grafiky se na PC sama nezapnou, vynuť je parametrem (např. pevné části). Náhled z PC nenahrazuje ověření na zařízení (GPU, shadery, výkon, dotyk) a ve výsledku se tak označí.

## Kdo měří a kam se zapisuje

- Měření a zápis výsledků dělá pracovní agent podle [work/ai-workflow.md](../../work/ai-workflow.md) §1.
- Naměřená čísla se neupravují odhadem. Výsledky patří do `work/benchmarks/` (existující soubory ukazují formát) a odkaz na ně do [work/INDEX.md](../../work/INDEX.md).
- Neověřené zařízení nebo svět v předání výslovně uveď jako mezeru.
