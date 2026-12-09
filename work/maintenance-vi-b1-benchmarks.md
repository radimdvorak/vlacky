# Maintenance VI-B1: fixtury živých scénářů a ověření aktivity (PC)

- **Datum:** 2026-12-09
- **Výchozí revize:** `300f47d` (`maintenance/vi-a-rendering-audit`)
- **Větev:** `relay/role-pracovn-agent-benchmarkov-fixtury-p`, měřicí commit **`3cb6542`** (`bench: add VI-B1 live scenario fixtures and activity checks`)
- **JSON:** [benchmarks/maintenance-vi-b1-fixtures-pc-2026-12-09.json](benchmarks/maintenance-vi-b1-fixtures-pc-2026-12-09.json)
- **Stav:** fáze 1 hotová na PC. Android (A7, G73) v této fázi **nebyl spuštěn**; příkazy jsou níže. A/B s `B1A`–`B1D` patří do fáze 2.

> [!IMPORTANT]
> Čísla pocházejí z **jednoho čistého běhu** každého scénáře na PC (`Inspiron 16 Plus 7630`, `RTX 4060 Laptop`, `OpenGL ES 3.3.0`, 1280×720). Nejsou to ABBA mediány. Opakovatelnost je ověřená jen částečně (S1 běžel dvakrát; první běh proběhl pod zatížením stroje a měl 3D hodnoty o ~7 ms vyšší, proto je v JSON jen druhý, čistý běh).

## 1. Co scénáře řeší

`regular` a `stress` jsou dlouhodobé reference a **zůstaly beze změny** (`experiments/view3d/fixtures.gd` nebyl upraven; změny jsou jen v nových souborech a v kódu gated na `scenario != ""`). Oba ale neobsahují hřiště, loďky, zahrady ani lampy. Dosavadní speciální profily měly jen část pohledů a žádné ověření, že objekty skutečně žijí:

| Existující profil | Co umí | Co chybělo |
|---|---|---|
| `gameplay_playground` | 6 případů `map_*` / `overview_*` pro 0, 1 a 6 hřišť, aktivita hřiště (houpačka, kolotoč, skluzavka) | jen 2D mapa a 3D nadhled; žádná kabina, řidič, dav ani mlha; žádné pole aktivity v reportu; kamera standardních pohledů hřiště nevidí |
| `gameplay_boat_streams` | 4 plující loďky ve vlastním světě s mosty, vzdálenosti loděk už kontroluje | vlastní svět bez auta (pohled „řidič“ by neměl co sledovat), jen 4 pohledy, žádné hřiště/zahrady/lampy |
| `gameplay_garden` | 0/1/6 zahrad | zahrady bez postaviček, takže nikdo nezalévá (`draw:garden.gd = 0`, VI-A) |
| `regular` / `stress` | plný svět, doprava, přejezdy, vlaky | 0 hřišť, 0 loděk, 0 zahrad, 0 lamp |

## 2. Nové scénáře S1–S4

Všechny scénáře stojí na **stejném snapshotu jako `stress`** (`fixture=stress`, gameplay fixtura s parkovištěm a depem) a objekt navíc přidávají před měřicím oknem nástroji hry (`_select_tool`, `_begin_feature`, `_attach`, `_boat_placement`), bez ukládání a bez změny produkčního nastavení. Každý pohled dostane čerstvý svět ze stejného snapshotu, takže všechny pohledy vidí totožný svět.

| Scénář | Objekty navíc | Ověřovaná aktivita |
|---|---|---|
| **S1** | 1 hřiště (3 děti: houpačka, skluzavka, věž; houpačka rozhoupaná, kolotoč roztočený) | aktivní hřiště, `swing_motion`, `carousel_motion`, `slide_progress` |
| **S2** | 6 hřišť stejného typu | totéž pro 6 hřišť |
| **S3** | 4 plující loďky ve dvou tocích fixtury | `boats_moved`, ujetá vzdálenost každé loďky, `boats_sailing` |
| **S4** | 1 hřiště, 2 zahrady se 4 postavičkami u záhonů, 4 loďky, 6 lamp, večer; vlak čekající na nádraží s běžícím odpočtem `Train._wait_indicator` a vlak 70 jednotek před přejezdem | vše z S1 a S3 + zalévání (`garden_wet_beds`), změny závor a doba zavřeno, odpočet čekajícího vlaku, počet svítících lamp |

**Pohledy:** všech 9 standardních gameplay pohledů (`map`, `parking`, `depot`, `near`, `cab`, `driver`, `crowd`, `crowd_2d`, `driver_fog`) a k tomu jeden cílený pohled na scénu (`plots_overview` pro S1/S2/S4, `boats_overview` pro S3/S4). `driver_fog` má jako u stress 20 s, ostatní 8 s. Rozlišení, kvalita, počet objektů ani rychlost simulace se nesnižují (`-Uncapped`, produkční `RenderOptions.gameplay`, LOD zapnutý).

**Determinismus:** hřiště, zahrady, loďky i lampy mají pevné pozice a stejné pořadí; lodě dostávají semínko z pozice (`Boat._pick_seed`); vlak se parkuje na offset nádraží a přejezd se hledá deterministicky podle tratě. `snapshot_sha256` je u S1–S4 shodný (`25465f45…`). Fixtura sama selže (`assert`/`push_error`), pokud objekt nelze umístit.

## 3. Ověření aktivity v reportu

Každý případ má v JSONu `activity`:

- `start` a `end` – stav **jen na začátku a na konci měřicího okna**: počet a aktivita hřišť, úhly houpačky a kolotoče, počet a mokré záhony zahrad, vodící postavičky, plující loďky, čekající vlaky a jejich zbývající odpočet, počet přejezdů a zavřených závor, počet lamp a svítících, `evening`.
- `counters` – veličiny, které nejdou zjistit ze dvou vzorků: `swing_motion` (součet |Δ úhlu|), `carousel_motion`, `slide_progress` (max. postup dítěte na skluzavce), ujetá vzdálenost loděk, `boats_moved`, `crossing_changes` (přechod závory přes 0,5), `crossing_closed_seconds`, `waiting_seconds` (součet skutečně uběhlého odpočtu), `waiting_segments` (kolikrát odpočet začal), `watered_beds`.
- `ok` a `problems` – scénář se vyhodnotí jako **neplatný** (`push_error` → prázdný report → nenulový exit), když očekávaná činnost neproběhla. Prahy: houpačka ≥ 1,0 rad na hřiště, skluzavka ≥ 0,5, loďky ≥ 20 jednotek celkem a ≥ 3 loďky ≥ 5 jednotek, přejezd ≥ 2 změny a ≥ 0,2 s zavřeno, odpočet ≥ 1 s, ≥ 1 zalévaný záhon, 6 lamp a všechny svítí.

**Cena vzorkování:** stav na okrajích okna je zdarma; čítače se vzorkují **10 Hz** (ne per-frame) a měří si vlastní čas. Naměřeno 7–10 ms na 65–77 vzorků (S4), tj. ~1,1 ms/s ≈ **0,02 ms na snímek při 60 FPS** (0,1–0,2 % snímku). Pro srovnání: diagnostika `-ScriptDiag` přidává 0,4–1,8 ms/snímek, takže vzorkování je řádově levnější a do plynulosti nezasahuje.

## 4. Výsledky na PC (jeden čistý běh na scénář)

P95 celého snímku, limit PC ≤ 33,3 ms. Hodnoty jsou z JSONu; `main` = průměr `main_update`, `act` = ověření aktivity.

### S1 – jedno hřiště

| Pohled | Typ | P50 | P95 | main | act |
|---|---|---:|---:|---:|---|
| map | 2D | 8,75 | 10,89 | 6,25 | ✓ |
| parking | 3D | 11,26 | 12,47 | 9,08 | ✓ |
| depot | 3D | 10,68 | 12,72 | 8,70 | ✓ |
| near | 3D | 11,37 | 12,49 | 9,04 | ✓ |
| cab | 3D | 11,72 | 13,21 | 9,67 | ✓ |
| driver | 3D | 12,11 | 13,46 | 9,77 | ✓ |
| crowd | 3D | 13,63 | 15,93 | 11,12 | ✓ |
| crowd_2d | 2D | 9,40 | 11,23 | 7,55 | ✓ |
| driver_fog (20 s) | 3D | 11,77 | 18,11 | 10,09 | ✓ |
| plots_overview | 3D | 13,42 | 14,73 | 10,94 | ✓ |

### S2 – šest hřišť

| Pohled | Typ | P50 | P95 | main | act |
|---|---|---:|---:|---:|---|
| map | 2D | 19,96 | 22,90 | 16,33 | ✓ |
| parking | 3D | 21,57 | 24,75 | 19,47 | ✓ |
| depot | 3D | 21,49 | 26,60 | 19,36 | ✓ |
| near | 3D | 23,44 | 27,04 | 20,48 | ✓ |
| cab | 3D | 21,82 | 25,02 | 19,65 | ✓ |
| driver | 3D | 20,99 | 23,45 | 18,39 | ✓ |
| crowd | 3D | 20,13 | 22,85 | 17,36 | ✓ |
| crowd_2d | 2D | 14,11 | 17,74 | 12,57 | ✓ |
| driver_fog (20 s) | 3D | 19,15 | 25,82 | 15,13 | ✓ |
| plots_overview | 3D | 24,04 | 27,81 | 21,38 | ✓ |

### S3 – čtyři plující loďky

| Pohled | Typ | P50 | P95 | main | act |
|---|---|---:|---:|---:|---|
| map | 2D | 11,07 | 13,11 | 7,44 | ✓ |
| parking | 3D | 11,29 | 12,80 | 9,31 | ✓ |
| depot | 3D | 11,52 | 14,19 | 9,40 | ✓ |
| near | 3D | 12,60 | 15,27 | 10,16 | ✓ |
| cab | 3D | 12,56 | 19,09 | 11,39 | ✓ |
| driver | 3D | 17,64 | 22,87 | 14,18 | ✓ |
| crowd | 3D | 14,54 | 20,92 | 13,49 | ✓ |
| crowd_2d | 2D | 8,72 | 10,72 | 6,95 | ✓ |
| driver_fog (20 s) | 3D | 12,78 | 15,80 | 10,53 | ✓ |
| boats_overview | 3D | 13,90 | 18,29 | 11,76 | ✓ |

### S4 – kombinovaný živý svět (večer)

| Pohled | Typ | P50 | P95 | main | act |
|---|---|---:|---:|---:|---|
| map | 2D | 21,61 | 24,77 | 18,01 | ✓ |
| parking | 3D | 15,80 | 19,78 | 13,59 | ✓ |
| depot | 3D | 15,88 | 20,09 | 13,52 | ✓ |
| near | 3D | 15,81 | 20,23 | 13,55 | ✓ |
| cab | 3D | 21,87 | 26,43 | 18,37 | ✓ |
| driver | 3D | 21,55 | 24,86 | 18,60 | ✓ |
| crowd | 3D | 22,30 | 25,20 | 17,45 | ✓ |
| crowd_2d | 2D | 22,66 | 28,34 | 20,34 | ✓ |
| driver_fog (20 s) | 3D | 13,45 | 24,11 | 12,97 | ✓ |
| plots_overview | 3D | 15,39 | 20,93 | 14,15 | ✓ |
| boats_overview | 3D | 19,64 | 26,50 | 16,56 | ✓ |

**Všechny pohledy splňují PC limit P95 ≤ 33,3 ms.** Nejvyšší naměřená hodnota je 28,34 ms (S4 `crowd_2d`).

### 4A. Ověřená aktivita (pohled `map`, stejná čísla i v ostatních pohledech)

| Pole | S1 | S2 | S3 | S4 |
|---|---:|---:|---:|---:|
| hřiště / aktivní na začátku | 1 / 1 | 6 / 6 | – | 1 / 1 |
| `swing_motion` (rad) | 4,92 | 29,15 | – | 4,88 |
| `carousel_motion` (rad) | 3,65 | 21,81 | – | 3,63 |
| `slide_progress` | 0,98 | 0,98 | – | 0,97 |
| loďky / plující na konci | – | – | 4 / 4 | 4 / 4 |
| ujetá vzdálenost loděk (jednotky) | – | – | 504,6 | 437,6 |
| loďky ≥ 5 jednotek | – | – | 4 | 4 |
| změny závor | 20 | 20 | 20 | 14 |
| doba zavřeno (s) | 19,03 | 21,84 | 18,83 | 15,69 |
| odpočet vlaku (s) / úseků | 5,60 / 4 | 5,19 / 4 | 6,10 / 4 | 10,92 / 3 |
| zalévané záhony | – | – | – | 4 |
| lampy / svítí | – | – | – | 6 / 6 |
| svítí (3D reflektory) | – | – | – | 0 (LOD nadhledu) |

Poznámky:

- „aktivní na začátku“ je počet hřišť s `is_processing()` na začátku okna; na konci 20s mlhového pohledu už hřiště dobíhají (houpačka utlumí, kolotoč zastaví), proto se aktivita na konci nekontroluje – rozhoduje nasčítaný pohyb.
- `waiting_segments` u S4 = 3: kromě zaparkovaného vlaku čekají i další vlaky fixtury na svých nádražích, takže součet odpočtů (10,92 s) převyšuje délku okna.
- `lamp_lights_3d = 0` v nadhledu je správně: hybridní stínové osvětlení má v širokém nadhledu LOD 0. Ověřuje se `lamps_lit` (2D stav `world._evening`), který je 6/6; reflektory se rozsvítí až v blízkých pohledech.

### 4B. Čím se to liší od `stress` (stejný den, jeden orientační běh)

| Běh | Pohled `map` P50/P95/main | Pohled `near` P50/P95/main |
|---|---|---|
| `stress` (`-Gameplay -IncludeCrowd`, reference) | 10,34 / 14,94 / 6,74 | 13,10 / 18,57 / 10,69 |
| S1 (1 hřiště) | 8,75 / 10,89 / 6,25 | 11,37 / 12,49 / 9,04 |
| S2 (6 hřišť) | 19,96 / 22,90 / 16,33 | 23,44 / 27,04 / 20,48 |
| S3 (4 loďky) | 11,07 / 13,11 / 7,44 | 12,60 / 15,27 / 10,16 |
| S4 (živý večer) | 21,61 / 24,77 / 18,01 | 15,81 / 20,23 / 13,55 |

- **Šest hřišť** přidá proti referenci ~+9,6 ms `main` v `map` i `near` (16,33 resp. 20,48 ms), což odpovídá VI-A (7–8 ms za 6 hřišť, zde mírně víc kvůli aktivním kolotočům a skluzavkám).
- **Čtyři loďky** přidají v `map` ~+0,7 ms `main` (7,44 ms) a v `near` ~-0,5 ms (v šumu); VI-A uvádí 0,39–0,48 ms `_draw` + 0,25–0,32 ms `_process`.
- **Jedno hřiště** se ve `map` proti referenci neprojeví (6,25 vs 6,74 ms) – standardní mapa má hřiště mimo záběr a kresba je v tomto pohledu levná; cílený `plots_overview` je 13,42 ms P50, tedy rozdíl je vidět tam. To je důvod, proč S1 slouží hlavně k ověření, že scénář nežije „naprázdno“, a pro A/B jsou nosné hlavně S2–S4.
- **S4** má nejvyšší 2D `map` (18,01 ms `main`) – kombinace večera, lamp, zahrad, hřiště a loděk. A/B uvnitř S4 je platné (obě ramena mají stejný večer), ale meziscénární srovnání `map` není 1:1.
- Orientační kontrola staršího profilu `gameplay_playground` (stejný den) dala `map_0` 4,47, `map_1` 5,85 a `map_6` 12,21 ms `main`, tj. ~1,4 ms na hřiště a ~7,7 ms za 6 – fixtura se chová jako dřív.

## 5. Příkazy

### PC (hotovo, znovu spustitelné)

```powershell
# z kořene worktree, Godot z %LOCALAPPDATA%\Vlacky\android-tools.json nebo -Godot
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S1 -Uncapped -TimeoutSeconds 900
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S2 -Uncapped -TimeoutSeconds 900
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S3 -Uncapped -TimeoutSeconds 900
.\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario S4 -Uncapped -TimeoutSeconds 900
```

Skript vypíše `Logy a případné snímky: %TEMP%\vlacky-3d-pc-…`; plný report je v `pc-frame-comparison.json` v tomto adresáři. Scénář se **nepoužívá** s `-Gameplay`, `-PeopleOnly` ani s jiným gameplay profilem – kombinace skript odmítne. `-PerfFixes` jde přidat (fáze 2), `-Scenario` na něm není závislý.

### Android – Galaxy Tab A7 (USB, `-Device R9TR30LB53J`)

```powershell
$adb = 'C:\Users\drad\AppData\Local\Android\Sdk\platform-tools\adb.exe'
& $adb devices
$dev = 'R9TR30LB53J'
$root = "$env:TEMP\vlacky-maint-vi-b1"
New-Item -ItemType Directory -Force -Path $root | Out-Null

# první běh: skript sestaví APK a nainstaluje ho přes stávající instalaci
.\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled `
    -Fixture stress -Scenario S1 -TimeoutSeconds 900
# skript vypíše "Reusable APK: <cesta>"; další tři scénáře použijí stejné APK bez instalace
$apk = '<cesta z výstupu Reusable APK>'
foreach ($s in @('S2','S3','S4')) {
    .\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $apk -ReuseInstalled `
        -Fixture stress -Scenario $s -TimeoutSeconds 900
}
```

### Android – Moto G73 5G (Tailscale, `-Device 100.80.203.28:<port>`)

```powershell
$adb = 'C:\Users\drad\AppData\Local\Android\Sdk\platform-tools\adb.exe'
$port = '<PORT_Z_NASTAVENI_TEL>'      # Nastavení → Možnosti pro vývojáře → Bezdrátové ladění
& $adb connect "100.80.203.28:$port"
& $adb devices
$dev = "100.80.203.28:$port"

.\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled `
    -Fixture stress -Scenario S1 -TimeoutSeconds 900
$apk = '<cesta z výstupu Reusable APK>'
foreach ($s in @('S2','S3','S4')) {
    .\tools\experiment-3d-android.ps1 -Device $dev -KeepInstalled -Apk $apk -ReuseInstalled `
        -Fixture stress -Scenario $s -TimeoutSeconds 900
}
```

Pravidla: jen balíček `cz.vlacky.hra.benchmark` (skript jiný APK odmítne), vždy `-KeepInstalled` a `-Device`, jen SDK `adb.exe`, logy a APK jen do `%TEMP%\vlacky-*`. A7 limit P95 ≤ 40 ms, G73 ≤ 33,3 ms. V této fázi **nebylo nic z Androidu spuštěno**; ověřena je jen syntaxe obou skriptů (`Parser::ParseFile`) a cesta `-Scenario` na PC. `-WhatIf` tyto skripty neumí.

### Příprava ABBA pro fázi 2

`-Scenario` a `-PerfFixes` jsou nezávislé, takže pořadí jde skriptovat bez zásahu do runneru:

```powershell
$variants = @('0', 'O1+O2+B1A+B1B+B1C+B1D')   # A = bez optimalizací, B = produkce s B1
foreach ($s in @('S1','S2','S3','S4')) {
    foreach ($order in @($variants, @($variants[1], $variants[0]))) {
        foreach ($fix in $order) {
            .\tools\experiment-3d.ps1 -Benchmark -Fixture stress -Scenario $s -PerfFixes $fix -Uncapped -TimeoutSeconds 900
        }
    }
}
```

Na Androidu stejný cyklus s `-Device $dev -KeepInstalled -Apk $apk -ReuseInstalled`. Dokud není sloučená implementace `B1A`–`B1D` a rozšířený `ValidatePattern` v `tools/experiment-3d*.ps1`, kombinace `B1*` skript odmítne – to je očekávané a v této fázi se nespouští.

Finální A7 ABBA s diagnosticky vypnutou pojistkou (`-FrameGuard off`), produkční sérií `on` a pamětí: [maintenance-vi-b1-final-a7.md](maintenance-vi-b1-final-a7.md).

## 6. Otevřené body a rizika

- **Jednorázová měření, ne ABBA.** Čísla jsou orientační a mezi běhy kolísají (±2–7 ms podle zatížení notebooku); první S1 běh byl zřetelně zatížený a nebyl do JSONu použit. Pro rozhodování o B1 slouží až ABBA ve fázi 2.
- **Android neověřen.** Nejsou čísla z A7 ani G73; chování `-Scenario` na Androidu je připravené (menu + request), ale neotestované na zařízení.
- **S1 ve `map`.** Standardní mapa hřiště nevidí, takže rozdíl proti `stress` je v tomto pohledu v šumu; aktivita je doložená a cílený `plots_overview` rozdíl ukáže. Pokud má S1 sloužit i jako „hřiště na mapě“, je potřeba jiná kamera nebo umístění – to by ale změnilo scénář, proto se to teď nedělalo.
- **S4 večer.** Večerní 2D kresba zvedá `main` oproti denním scénářům (map 18,01 ms); není to artefakt fixtury, ale produkční stav. A/B uvnitř S4 je korektní, meziscénární srovnání 2D mapy ne.
- **`lamp_lights_3d`** je v nadhledu 0 (LOD); ověření svícení stojí na `lamps_lit`, ne na počtu 3D reflektorů.
- **Vzorkování aktivity** běží 10 Hz i v měřicím okně (naměřeno ~0,02 ms/snímek). Pokud by někdo chtěl absolutně čistou plynulost, jde ho vypnout jen úpravou kódu; pokládám to za zbytečné, protože cena je pod rozlišením časovače.
- **Chování `regular`/`stress`** je zajištěno gatingem (`scenario != ""`); ověřeno jen na PC, ale kód se v jejich cestě nemění (nové větve se neprovedou). Doporučuji při review zkontrolovat, že `scenario_cases` je všude podmíněné.
