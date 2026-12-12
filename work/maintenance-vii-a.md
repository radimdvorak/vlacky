# Maintenance VII-A – pomalé snímky na Galaxy Tab A7

Periodická obnova přání postaviček vysvětluje vysoký P95 původní škálovací scény. Její úplná izolace snížila P95 z 57,0 na 42,4 ms. V běžném `regular/near` má velký vliv velikost 3D bufferu a srovnání se zdrojem 0.35.0 vyšlo v ustáleném provozu téměř shodně.

Základ je Character Art VI Integration `1eb536c`. Srovnání s 0.35.0 používá její zdrojovou revizi `3dab24f` a stejný Godot 4.7.2. Všechny nové běhy proběhly na Galaxy Tab A7 (SM-T500, Android 12, Adreno 610, Compatibility/OpenGL ES) v odděleném `cz.vlacky.hra.benchmark`, aktualizovaném na místě. [Souhrnná data](benchmarks/maintenance-vii-a-a7-2026-12-12.json) obsahují histogramy, skupiny snímků a jednotlivé extrémy. Nezkrácené stopy a řádky po snímcích jsou v `%TEMP%\vlacky-vii-a-data` a ve složkách `vlacky-tablet-3d-*` podle cest vypsaných wrappery. Produkční kód v `scripts/` se při diagnostice neměnil.

## Podmínky a srovnatelnost

| Měření | Scéna, doprava a obraz | Časování a měřicí režie |
|---|---|---|
| [VI Integration – scaling na displeji](character-art-vi-integration.md#škálování-a-limity-na-a7-2026-12-12-na-displeji) | Vlastní pevná kamera nad `regular` s přidaným davem, 13 vozidel, 56 objektů v 3D seznamu nákladu. Na A7 1280×768 v SubViewportu, Android Surface 2000×1200, MSAA 2×, vlastní 3D větev s výchozími stíny `WorldView`, 2D mapa i lišta skryté cull maskou. U osmi viditelných postav 426 draw calls / 495 tisíc trojúhelníků. | Guard se v této cestě nepoužívá. Sonda žádá VSync off a nastavuje `Engine.max_fps = 0`. Snímky jsou intervaly `frame_post_draw → frame_post_draw`. `main_update` zde zahrnuje vše od předchozího post-draw do pre-draw včetně práce sondy a případného čekání. 25 s po 5 s zahřátí, jeden průchod. |
| VI Integration – dřívější mobilní běhy | Před změnou `441bc2b` chyběl spolehlivě viditelný SubViewport na displeji. | Výsledky patří k sondě před ověřením výstupu na displeji. |
| [VI-A](maintenance-vi-a-measurement.md#6a-plynulost-na-a7-e9d7262-bez-sond-regular-1-stress-3) | Herní pohledy v `regular` a ve `stress` s aktivní dopravou. | Čistý `regular/near` P95 33,85 ms, `stress/near` 42,16 ms a `stress/driver` 52,00 ms. Samostatný `ScriptDiag` přidával ve 3D `stress` 3,8–6,0 ms do `main_update`. |
| [VI-E5](maintenance-vi-e5-results.md) a [VI-E](maintenance-vi-e-results.md) | `stress` má 32 aut a 5 vlaků. `near` 1280×768 bez stínů, `cab` 1600×960 se stíny. S2/S3 přidávají aktivní hřiště nebo loďky. | V E5 bez guardu a bez CPU sond P95 `stress/near` 42,89 ms celé okno, 41,09 ms po 10 s. Se sondami 51,66 ms celé okno. Ve finále VI-E `stress/near` 42,06 / 40,85 ms. |
| [VI-B1](maintenance-vi-b1-a7-confirm.md) | S2 `regular` s hřišti, u ramene A guard snížil 3D buffer na 1088×653, B zůstal na 1280×768. | P95 56,18 / 34,88 ms při souběžné změně B1 a rozlišení. Historický výsledek ukazuje význam 2D práce a kontroly guardu. |
| VII-A E5 `regular/near` | Pevný herní pohled (camera mode 1), 10 aut, 3 vlaky, 9 kolejí, 1280×768 bez stínů, ~261 draw calls a 160 tisíc trojúhelníků. 2D mapa je vyřazena z kresby a herní 3D ovládání zůstává viditelné. | VSync report 1, FPS cap 0, guard off/0. `main_update` začíná až uvnitř `process_frame` po fázi `before`. Plynulost bez `CpuProbe`, viewportových časovačů a Perfetta. |

Osm až 36 je počet **viditelných** postav ve škálovací sondě. Nadbytečné postavy zůstávají v `_cargo` zaparkované mimo výřez (`walk_benchmark.gd`, `_park` a `_reset_scene`). Mimo výřez proto zůstává práce, která prochází náklad celého světa. Statická chůzová animace znamená statický 3D model, postavy se přitom v simulaci pohybují po svých trasách. Surový původní log potvrdil 0 animovaných a stejný počet vozidel ve všech statických ramenech. P95 po 10 s byl pro 8/16/24/36 postav 56,44 / 56,91 / 55,68 / 57,14 ms. Samotné vynechání úvodu vysoký chvost neodstranilo.

## Párové srovnání se zdrojem 0.35.0

Jednou na revizi, oba běhy 45 s, stejné soubory E5 harnesse, stejná kamera a stejný SHA-256 snapshotu `e0314f512a02c9993c2834d0f121cdc2972ab6b44a55855de4a0760eac186bde`. Obě revize mají chůzovou animaci výchozí vypnutou (0.35.0 ji ještě nemá). Auto/vlak ujely 21 875/6 176 a 21 844/6 190 jednotek. P50/P95/P99 v ms.

| Zdroj | Celé okno | 10–45 s | Průměr `main_update` od 10 s |
|---|---:|---:|---:|
| 0.35.0 `3dab24f` | 28,50 / 35,30 / 37,77 | 28,44 / 35,33 / 37,31 | 15,84 |
| Integrace `1eb536c` | 28,66 / 35,52 / 37,51 | 28,61 / 35,49 / 37,16 | 16,05 |

Rozdíl ustáleného P95 je +0,16 ms. Regrese ustáleného `regular/near` se v tomto páru neprojevila. Maximální snímek 57,61 → 153,49 ms nastal v počáteční části jednoho běhu. U integrační špičky v 1,25 s zabral úsek pre→post draw 120,90 ms, takže ji vyhodnocujeme zvlášť. Pro zátěž se stejnou kamerou a dodatečným davem jako ve škálování nemáme ekvivalentní 0.35.0 měření.

## Původní škálovací scéna na displeji

Znovu spuštěné stejné APK (`E6CC0EBA…F81EF`), první segment `scale-8-static`, mělo P50 **37,98 ms**, P95 **59,57 ms** a P99 **62,08 ms**. P95 po 10 s byl 59,60 ms. V tomto běhu současně běžela 18s diagnostická stopa Perfetto, proto čísla pro plynulost bereme z původního běhu. Baterie 28,0 → 28,5 °C a Android Thermal Status 0 před i po. Frekvence CPU v zachycených událostech velkého clusteru 1,056–2,016 GHz. Čítač GPU frekvence ani GPU execution timeline v zachycené stopě k dispozici nebyly.

Stopa obsahuje 466 úplných intervalů od konce `eglSwapBuffers` ke konci dalšího `eglSwapBuffers`. Tento výřez a časová hranice se liší od Godotova 25s segmentu. `GLThread` zahrnuje herní kód i CPU práci ovladače. Podskupina běžných intervalů je P40–P60, pomalých horních 5 %. Hodnoty jsou mediány v ms.

| Skupina | n | Interval | GLThread na jádře | Runnable | Blokovaný | `eglSwapBuffers` | Čekání na fence uvnitř swapu |
|---|---:|---:|---:|---:|---:|---:|---:|
| běžné | 95 | 38,18 | 28,57 | 0,00 | 9,60 | 10,76 | 8,91 |
| nejpomalejší | 23 | 50,60 | 49,47 | 0,03 | 0,83 | 1,91 | 0,01 |

Tři nejdelší swap intervaly byly 53,98 / 53,74 / 53,46 ms. Z toho GLThread běžel 52,94 / 52,92 / 52,36 ms a swap trval 2,07 / 1,99 / 2,14 ms. Výpočet na hlavním EGL vlákně tedy tvoří chvost této stopy. Časově vážená frekvence velkých jader při běhu vlákna měla medián 1,19 GHz v obvyklé skupině 37,9–38,5 ms a 1,26 GHz v horních 5 %. Ve vzorku špičky neprovázel pokles frekvence. Běžná zátěž obsahuje čekání na fence. Délka čekání ani zbytek po odečtení `main_update` neposkytují čas běhu GPU.

Histogram swap intervalů ze stopy, s uzavřenou dolní hranicí binu: **25–30 ms 34**, **30–35 ms 10**, **35–40 ms 377**, **40–45 ms 10**, **45–50 ms 20**, **50–55 ms 15**. Z 22 rozestupů nejpomalejších intervalů jich 13 spadá kolem 0,4 s a 5 kolem 0,8 s (zaokrouhlení na 0,1 s). `scripts/main.gd:814` spouští `_refresh_wishes` každých 0,4 s herního času. Tuto konkrétní práci testuje cílená sonda v další části.

Výstup na displeji má vlastní časovou řadu. `SurfaceFlinger --latency` nad skutečnou vrstvou `SurfaceView … (BLAST)` benchmarku ukázal periodu 16,67 ms a ve vzorku původní scény 88 intervalů po 2 obnovách a 37 po 3 obnovách (125 celkem), tedy P95 zhruba 50,16 ms. V běžném `regular/near` bylo ve vzorku 34 intervalů po 1 obnově a 92 po 2, P95 33,52 ms. Každý vzorek je přibližně jen posledních 128 záznamů vrstvy. Přeskakování obnov displeje vysvětluje schody prezentace. Systémový FrameTimeline neměl pro tuto herní SurfaceView odpovídající aplikační snímky. [Dokumentace Perfetto](https://perfetto.dev/docs/data-sources/frametimeline)

### Izolace periodické obnovy přání

`a7wish` (`ecdbb31`) přebírá kameru, obsazení 5 postaviček + 3 zvířátek, obnovu výchozích poloh dopravy a nastavení vykreslení z původního `scale-8-static`. Všechna ramena běží přes stejnou odvozenou třídu Main z `experiments/view3d/wish_probe_main.gd`. A volá původní tělo `_refresh_wishes`, B ho přeskočí, časovač dál tiká. Přání a změny stavu uvnitř této funkce se v B zmrazí. Jde o izolační horní odhad úspory. Každé rameno má 5 s zahřátí a 25 s měření, zapnutý `CpuProbe`, měření `wish_ms` a řádky JSONL. Perfetto při ABBA neběží. Tyto časy slouží k atribuci a k určení účinku izolace. Referenci plynulosti tvoří původní škálovací běh a čistý `regular/near`.

| Rameno | Naměřené snímky | P50 | P95 | P99 | Počet / průměrná délka volání wishes | Snímky nad 50 ms |
|---|---:|---:|---:|---:|---:|---:|
| A1 | 652 | 37,73 | 56,71 | 64,25 | 60 / 20,17 ms | 59 |
| B2 | 659 | 37,70 | 42,41 | 44,18 | 60 / 0,002 ms | 1 |
| B3 | 656 | 38,01 | 42,30 | 43,90 | 59 / 0,002 ms | 2 |
| A4 | 656 | 37,67 | 57,21 | 63,72 | 59 / 20,31 ms | 56 |

Průměr P95 A → B klesl **56,96 → 42,36 ms (−14,60 ms, −25,6 %)**. Tím v této sondě zmizelo **86 % mezery k 40 ms**. Snímků nad 50 ms ubylo ze 115 na 3 za srovnatelných 50 s. Počty 8 viditelných a 0 animovaných postaviček platily v každém rameni. Všechna ramena sledovala 13 vozidel, která ujela 274–322 m. Baterie 27,5 → 28,5 °C, termální stav 0. První pokus přerušil výpadek hostitelského ADB a jeho neúplné údaje do ABBA nevstupují. Opakování použilo ověřený hash už nainstalovaného APK a vyzvednutí všech čtyř souborů po dokončení.

**Všech 66 snímků v horních 5 % obou ramen A obsahovalo volání `_refresh_wishes` v témže snímku.** Volání byla přibližně po 0,42 s reálného času a medián jejich délky byl 18,64 / 19,97 ms. Mediány běžných (P40–P60) a pomalých snímků níže uvádějí rozsah obou A ramen v ms. `main` je v této sondě interval od předchozího `frame_post_draw` do `frame_pre_draw` daného snímku.

| A1 a A4 | Běžné | Nejpomalejší |
|---|---:|---:|
| Snímek | 37,69–37,73 | 60,27–61,05 |
| `main` | 31,58–31,60 | 54,89–55,85 |
| `_refresh_wishes` | 0 | 22,09–22,60 |
| `view.sync` (sonda v rámci snímku) | 9,17–9,81 | 8,95–9,64 |
| `RoadTraffic` / `traffic.advance` | 5,84–6,34 / 5,28–5,77 | 6,06–6,78 / 5,34–6,10 |

Nejdelší zaznamenaný A1 snímek (77,25 ms v 23,33 s) měl 21,25 ms v obnově přání, 7,54 ms v `traffic.advance` a 8,53 ms v `view.sync`. Dopravní následek není vysvětlením typického chvostu v této scéně. V B zbyly jednotlivé špičky až 69,18 ms bez drahého volání a přibližně 23 % snímků přes 40 ms, takže odstraněním této jedné práce se rozpočet sám neuzavřel.

Neměnný P95 při vyšším počtu viditelných postav odpovídá tomu, jak je sonda postavená. Při škálování se měnila viditelnost a část 3D práce, takže P50 statiky vyrostl o 8,8 ms. `_refresh_wishes` však dál prochází `_cargo` celého světa včetně zaparkovaných postav. V každém A rameni zasáhne přibližně devět procent měřených snímků, a tudíž i P95. Podíl jednotlivých částí `_refresh_wishes` (dostupnost cílů, domovy, seskupování bublin) zatím rozdělený nemáme.

## Izolace v herním `regular/near`

Jeden APK z diagnostické revize `ad4d19f`, 34 s na běh, P50/P95/P99 v tabulce počítány od 10 s. Srovnávací běhy mají VSync 1, FPS cap 0, guard off, stejný pohled bez stínů, animaci nohou lidí i zvířat zakázanou a stejný vstupní snapshot. Zmenšení mění fyzický SubViewport (51 % méně pixelů) při stejném rozměru Android výstupu, takřka stejných draw calls a primitivách. Baterie v sadě 28,0–29,5 °C. Pozastavené rameno drží objekty na místě a zastavuje i zbývající hru řízenou simulační pauzou.

| Varianta | Rozlišení 3D | P50 | P95 | P99 | Průměr main | Snímky nad 40 ms |
|---|---:|---:|---:|---:|---:|---:|
| A1 základ | 1280×768 | 28,59 | 34,42 | 36,67 | 15,97 | 2 |
| B1 scale 0,70 | 896×538 | 21,86 | 23,46 | 24,58 | 14,11 | 0 |
| Simulace pozastavená | 1280×768 | 29,19 | 37,96 | 42,93 | 9,68 | 23 |
| A kontrola, se sondami | 1280×768 | 28,87 | 33,98 | 37,10 | 16,39 | 0 |
| A opakování | 1280×768 | 28,57 | 34,73 | 36,42 | 16,17 | 1 |
| B2 scale 0,70 | 896×538 | 21,90 | 23,47 | 24,31 | 14,13 | 0 |
| A2 základ | 1280×768 | 28,44 | 34,90 | 37,20 | 16,13 | 3 |

Přínos rozlišení se opakoval s živým provozem (auta přibližně 15–17 tisíc, vlaky 5,47 tisíce ujetých jednotek). V pořadí A1–B1–B2–A2, s vloženými diagnostickými běhy uvedenými v tabulce, klesl průměr dvou ustálených P95 **34,66 → 23,47 ms (−11,19 ms, −32 %)**. Přínos zahrnuje vše, co závisí na velikosti bufferu, včetně rasterizace, MSAA, kompozice a synchronizace. Renderovací režie se z těchto běhů nedá rozdělit na přesná procenta CPU a GPU. V pozastaveném běhu auta i vlaky ujely nulu a `main_update` zlevnil o asi 6,4 ms. P95 se v tomto pohledu zhoršil o 3–4 ms. Vyšší čas mezi fázemi lze ověřovat v systémové stopě, například kvůli frontám nebo změně frekvence po ubrání CPU práce.

### Atribuce po jednotlivých snímcích

Se zapnutými sondami, od 10 s, P40–P60 proti horním 5 % (169 / 43 snímků). Časy jsou mediány v ms. Sloupce mají překryv, například `traffic.advance` je část `RoadTraffic` a payloady jsou část `view.sync`.

| Metrika | Běžné | Nejpomalejší |
|---|---:|---:|
| Celý interval | 28,86 | 35,81 |
| `main_update` | 16,42 | 19,91 |
| `RoadTraffic` / `traffic.advance` | 4,08 / 3,68 | 4,52 / 4,04 |
| Podkroky dopravy | 1 | 1 |
| Vlaky | 1,18 | 0,07 |
| `view.sync` / payloady | 6,54 / 2,93 | 8,59 / 3,82 |
| Kamera / LOD | 0,13 / 0,04 | 0,16 / 0,05 |
| `before` / pre→post draw | 7,17 / 5,11 | 10,18 / 5,93 |
| CPU čas 3D viewportu z API | 3,02 | 2,91 |

Nejdelší ustálený snímek (39,13 ms v 17,47 s) měl `main_update` 26,20 ms, `advance` 3,59 ms a `sync` 6,24 ms. Další dva (38,76 a 37,91 ms) měly před hlavní aktualizací 10,48 a 11,00 ms a `sync` 8,75 a 8,71 ms. Stejná dominantní položka se tedy ve všech špičkách neopakuje. V horních 5 % nebyla silná perioda 0,4 s (7 ze 42 rozestupů), ani typické řetězení druhým podkrokem typické pro VI-E5 ve `stress`.

Compatibility v tomto běhu exportoval GPU čas 0,0 ms ve všech řádcích. To je pro GPU atribuci neinformativní výsledek. Změna průměru `main_update` se sondami byla kolem +0,3 ms, P95 se ve srovnání s čistými běhy nezhoršil. Režie samotného recorderu vyšla 0,146 ms/snímek se sondami a okolo 0,098 ms/snímek bez nich. Těžká sonda a čistá plynulost mají samostatné běhy. Ve VI-E5 byl vliv `CpuProbe` na silně zatíženou dopravu mnohem větší.

## Pořadí kandidátů

1. **Rozložit nebo zlevnit obnovu přání** (`scripts/main.gd:814`, `scripts/main.gd:3218`). Je to přímá příčina pravidelného chvostu. Změřit, kolik stojí zjišťování cílů, procházení všech postav a párová část `_refresh_wish_crowding`. Kandidátem je sdílet výsledky mezi voláními a rozložit práci v čase při zachování pravidel přání. **Naměřeno −14,60 ms P95** při úplném přeskočení těla sondou, tedy horní odhad pro následnou optimalizaci.
2. **Velikost 3D bufferu a nastavení frame guardu na A7.** **Naměřeno −11,19 ms P95** zmenšením z 1280×768 na 896×538 v `regular/near`. Nasadit nejdřív jako kontrolovaný test ve scéně s původním davem, spolu s posouzením ostrosti. Stíny a časování guardu samostatně změřené nejsou.
3. **Zlevnit `view.sync`, nejdřív synchronizaci payloadů** (`scripts/view3d/world_view.gd:2189`). V `regular/near` je to významná práce v běžných i pomalých snímcích a v původním záběru stojí kolem 9–10 ms. Změřit přínos omezení aktualizací položek mimo záběr se zachovaným návratem do záběru a viditelným pohybem. **Úspora zatím není změřená.**

Výsledky z různých scén se nesčítají. Zachycený CPU chvost ve škálovací scéně a prokázaná citlivost na rozlišení v běžném pohledu ukazují dva různé limity. Prezentace na 60Hz displeji je mění na kroky po obnovách. Přímý GPU čas, dlouhodobý termální průběh a ekvivalentní těžký záběr ve 0.35.0 zůstávají otevřené. Cílené měření potvrdilo provoz, fyzické rozlišení, validaci osmi postav a oba benchmarkové exporty. Kontrolou prošel také headless import a PowerShell parser. Full se při změnách omezených na diagnostiku nespouštěl.

## Opakování měření

Izolace obnovy přání sestaví vlastní variantu jen do benchmarkového balíčku. Čtyři soubory `vlacky-a7wish-*.jsonl` v adresáři běhu mají jeden řádek na snímek. `wish_ms`, `probe_sync_ms` a `traffic_advance_ms` odpovídají právě dokončenému snímku. Sloupec `sync_ms` měří ruční volání po post-draw, jeho práci do časů stejného snímku nezapočítávej.

```powershell
$device = '<sériové číslo Galaxy Tab A7>'
.\tools\character-walk-android.ps1 -WalkMode a7wish -Device $device -KeepInstalled
```

Z izolovaného worktree nastav sériové číslo připojeného Galaxy Tab A7. První příkaz sestaví a nainstaluje benchmarkové APK. V dalších bězích nastav `$apk` na výpis „Reusable APK“. Mezní hodnota 1 ms ukládá prakticky všechny řádky v lokalizovaném 34s běhu (recorder má strop 2 000 rozpadů, celé pole `frame_times` zůstává k dispozici). Vyhodnocení ustálené části spojuje `frame_times` s `frame_ends` a vybírá `t >= 10`.

```powershell
$device = '<sériové číslo Galaxy Tab A7>'
$common = @{
    Device = $device; KeepInstalled = $true; NoScreenshots = $true
    Fixture = 'regular'; Profile = 'hitch_gameplay'; HitchViews = 'near'
    FrameGuard = 'off'; HitchWalkLimit = '0'; MeasureSeconds = 34; SteadyFromSeconds = 10
    HitchThreshold = 1; HitchMinorThreshold = 1
}
.\tools\experiment-3d-android.ps1 @common -HitchNoProbes
$apk = '<vypsaná cesta k view3d.apk>'
.\tools\experiment-3d-android.ps1 @common -HitchNoProbes -Apk $apk -ReuseInstalled -HitchViewportScale 0.70
.\tools\experiment-3d-android.ps1 @common -HitchNoProbes -Apk $apk -ReuseInstalled -HitchTrafficOff
.\tools\experiment-3d-android.ps1 @common -Apk $apk -ReuseInstalled
```

Pár 0.35.0 a integrace lze zopakovat sestavením APK příkazem `tools/android.ps1 -Release -View3DProbe -Output $apk` v čistém worktree příslušné zdrojové revize (`3dab24f` a `1eb536c`). Výstupní `$apk` patří pod `%TEMP%\vlacky-*`. Z diagnostického worktree potom pro každé právě sestavené APK spusť stejný příkaz. První běh každé verze provede aktualizaci benchmarkového balíčku na místě.

```powershell
.\tools\experiment-3d-android.ps1 -Device $device -KeepInstalled -NoScreenshots -Apk $apk -Fixture regular -Profile hitch_gameplay `
    -HitchViews near -FrameGuard off -MeasureSeconds 45 -SteadyFromSeconds 10 `
    -HitchThreshold 40 -HitchMinorThreshold 35 -HitchNoProbes
```

Systémová stopa je samostatný běh. SDK `adb` s `-s $device` ověří `dumpsys window` (focus) a získá jméno benchmarkové vrstvy z `dumpsys SurfaceFlinger --list`. Samotná prezentace jde z `dumpsys SurfaceFlinger --latency '<přesný název BLAST vrstvy>'`: po řádku periody je skutečná prezentace ve druhém sloupci. Vyřazují se prázdné, nulové a nedokončené hodnoty, rozdíly sousedních prezentací se dělí periodou. Perfetto spouštěj přes `cat <konfigurace na zařízení> | perfetto --txt -c - -o <cesta ke stopě>`. Pro sběr stačí `linux.ftrace` s `sched/sched_switch`, `sched/sched_wakeup`, `power/cpu_frequency`, kategorií ATrace `gfx`, a `linux.process_stats`. Z intervalů mezi konci `eglSwapBuffers` vláken balíčku se sčítá průnik se stavem `Running` v `thread_state`. Délku `waitForever` ber jen uvnitř odpovídajícího swapu. [Dokumentace CPU frekvencí](https://perfetto.dev/docs/data-sources/cpu-freq)
