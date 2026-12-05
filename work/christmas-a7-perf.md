# Vánoční mód na Galaxy Tab A7: výkon proti běžné zimě

Měření 2026-12-04, Galaxy Tab A7 SM-T500, `R9TR30LB53J`, napájený a odemčený. Základ `920ba4d` (`main`, sloučený vánoční mód), větev `perf/christmas-a7`. Benchmark `cz.vlacky.hra.benchmark` zůstal nainstalovaný (`-KeepInstalled`); jednou sestavený APK se použil pro všechna tři spuštění přes `-ReuseInstalled`.

APK: `%TEMP%\vlacky-tablet-3d-50fbe5c55e9d4ce7a0e8d5f224b5fbda\view3d.apk`.

## Metoda

- Profil `gameplay_christmas` (`experiments/view3d/comparison.gd`, `christmas_fixture.gd`). Skutečný provoz: běžné zpracování SceneTree, herní lišta, sdílené modely s LOD (`model_lod_enabled = true`), pojistka rozlišení zapnutá, skutečný čas. Žádný pevný krok.
- Stejná scéna pro všechny případy: `regular` (10 silničních vozidel, 3 vlaky), dvě parkovaná auta s cestujícími, depo, 4 zastávky, 12 domků, 1 hřiště s 3 dětmi a 1 autobusová točna (obě umístěny herní cestou na první volné místo; profil hlásí `playgrounds=1`, `bus_terminals=1`). Bedýnky na nástupištích jsou součástí `regular`.
- Každý případ spawnuje svět z téhož snímku. Prostředí se nastaví po spawnu: A = `christmas=false`, B = `christmas=true`, obojí zima (`season=winter`) a měsíc 12 (`calendar_month=12`, nezávisle na systémových hodinách tabletu). Den = `evening=false`, večer = `evening=true`.
- Pohledy: nadhled (`overview`, režim 1), kabina vlaku (`cab`, režim 2), řidič auta (`driver`, režim 2). Každý případ 12 s měřeného intervalu po zahřátí.
- Ověření pohybu: vozidla se musí pohnout (`car_distance_world` ≥ 1, vlaky také). Ve všech 12 případech auta ujela ≈ 5 900–6 000 jednotek a vlaky ≈ 1 550 jednotek.
- Vykreslení všech 12 případů je v `results.json` (`%TEMP%\vlacky-tablet-3d-50fbe5c55e9d4ce7a0e8d5f224b5fbda`). Screenshoty `christmas_*.png` a `winter_*.png` ukazují rozdíl (dárky na nástupištích, věnce, aktivní tlačítko vánočního módu) a jsou v téže složce.

## Výsledky: `regular`, skutečný provoz, 12 případů

Časování: skutečný provoz (realtime, běžné zpracování). Limit: P95 ≤ 40 ms. Čísla jsou z `results.json`/logů, zaokrouhlená na 0,01 ms.

| Scéna | Režim | P95 (ms) | Průměr (ms) | P99 (ms) | Max / nejdelší snímek (ms) | Ujetí aut / vlaků (jednotky) | Viewport | Posouzení P95 ≤ 40 |
|---|---|---|---|---|---|---|---|---|
| regular | A zima, den, nadhled | 35,44 | 29,75 | 39,89 | 76,19 | 5 982,7 / 1 549,8 | 1280×768 | splněno |
| regular | A zima, den, kabina | 32,01 | 26,83 | 38,48 | 64,69 | 5 991,9 / 1 549,8 | 1600×960 | splněno |
| regular | A zima, den, řidič | 31,41 | 26,29 | 36,76 | 74,44 | 5 986,6 / 1 549,8 | 1280×768 | splněno |
| regular | A zima, večer, nadhled | 35,20 | 29,22 | 41,11 | 63,40 | 5 987,9 / 1 549,8 | 1280×768 | splněno |
| regular | A zima, večer, kabina | 31,07 | 26,59 | 39,86 | 63,77 | 5 981,2 / 1 549,8 | 1600×960 | splněno |
| regular | A zima, večer, řidič | 31,38 | 26,35 | 37,65 | 64,40 | 5 976,2 / 1 549,8 | 1280×768 | splněno |
| regular | B vánoční mód, den, nadhled | 35,35 | 30,01 | 40,63 | 61,59 | 5 985,8 / 1 549,8 | 1280×768 | splněno |
| regular | B vánoční mód, den, kabina | 31,65 | 27,30 | 41,74 | **183,76** | 5 910,9 / 1 549,6 | 1600×960 | splněno |
| regular | B vánoční mód, den, řidič | 31,81 | 26,88 | 37,64 | 64,84 | 5 986,6 / 1 549,8 | 1280×768 | splněno |
| regular | B vánoční mód, večer, nadhled | 35,48 | 29,78 | 40,95 | 63,68 | 5 976,1 / 1 549,8 | 1280×768 | splněno |
| regular | B vánoční mód, večer, kabina | 33,59 | 28,48 | 39,58 | 69,28 | 5 991,4 / 1 549,8 | 1600×960 | splněno |
| regular | B vánoční mód, večer, řidič | 33,54 | 27,81 | 39,51 | 71,50 | 5 985,4 / 1 549,8 | 1280×768 | splněno |

Pozn.: frame guard (pojistka rozlišení) v těchto případech nezasáhl (`guard = 0/0`). Počet snímků na případ je 400–457.

## Rozdíl B − A (vánoční mód − běžná zima), `regular`

| Pohled | Den: ΔP95 / Δprůměr | Večer: ΔP95 / Δprůměr |
|---|---|---|
| nadhled | −0,09 / +0,26 ms | +0,28 / +0,56 ms |
| kabina | −0,36 / +0,47 ms | +2,52 / +1,89 ms |
| řidič | +0,41 / +0,59 ms | +2,16 / +1,46 ms |

Všechny rozdíly jsou z jediného běhu na tabletu. Čtyři ze šesti dvojic (den nadhled, den kabina, den řidič, večer nadhled) mají rozdíl P95 do ±0,6 ms, což je v rámci možného šumu; neměřil jsem opakování, takže to nelze odlišit od šumu. Největší rozdíl je večer v kabině a u řidiče (+2,2 až +2,5 ms P95), i ten je jen z jednoho běhu.

Pozorované rozdíly ve vykreslování: průměrný počet volání kreslení v denním nadhledu byl v zimě cca 268 a s vánočním módem cca 349 (z logů `BENCH_3D`); přidané dekorace (dárky, věnce, stromky) zvyšují počet objektů, ale P95 zůstává pod limitem.

## Výsledky: `stress` (32 aut, 5 vlaků), skutečný provoz

| Scéna | Režim | P95 (ms) | Průměr (ms) | Max (ms) | Ujetí aut / vlaků | Viewport | Posouzení |
|---|---|---|---|---|---|---|---|
| stress | A zima, den, nadhled | 84,31 | 60,15 | 101,38 | 20 680,9 / 2 753,3 | 1088×653 | nesplněno |
| stress | A zima, den, kabina | 88,02 | 60,70 | 108,35 | 20 679,8 / 2 753,4 | 1360×816 | nesplněno |
| stress | A zima, den, řidič | 83,07 | 59,08 | 96,63 | 20 749,4 / 2 753,4 | 1088×653 | nesplněno |
| stress | A zima, večer, nadhled | 84,89 | 59,85 | 98,73 | 20 750,4 / 2 753,4 | 1088×653 | nesplněno |
| stress | A zima, večer, kabina | 85,87 | 61,80 | 98,03 | 20 601,8 / 2 753,4 | 1360×816 | nesplněno |
| stress | A zima, večer, řidič | 86,29 | 63,61 | 107,41 | 20 648,5 / 2 753,4 | 1088×653 | nesplněno |
| stress | B vánoční mód, den, nadhled | 84,97 | 60,48 | 100,87 | 20 812,9 / 2 753,4 | 1088×653 | nesplněno |
| stress | B vánoční mód, den, kabina | 86,29 | 61,15 | 98,72 | 20 654,1 / 2 753,3 | 1360×816 | nesplněno |
| stress | B vánoční mód, den, řidič | 86,42 | 61,11 | 96,36 | 20 721,3 / 2 753,4 | 1088×653 | nesplněno |
| stress | B vánoční mód, večer, nadhled | 86,07 | 61,32 | 92,39 | 20 778,2 / 2 753,4 | 1088×653 | nesplněno |
| stress | B vánoční mód, večer, kabina | 88,86 | 63,17 | 119,94 | 20 431,4 / 2 753,4 | 1360×816 | nesplněno |
| stress | B vánoční mód, večer, řidič | 87,76 | 64,81 | 98,37 | 20 529,4 / 2 753,3 | 1088×653 | nesplněno |

Stress běžel s pojistkou rozlišení: `guard = 1/1` ve všech 12 případech, takže se viewport snížil (1088×653 místo 1280×768, 1360×816 místo 1600×960). Výsledek není srovnatelný s `regular` a není to plnohodnotné měření běžného provozu; slouží jako horní mez zátěže (≈3× více aut než běžně).

## Kontrola regrese: `gameplay` (původní profil), `regular`, 7 případů

Stejný APK, pouze pro kontrolu, že se původní herní profil nezměnil. Porovnání s předchozím měřením (`work/3d-gameplay-tab-a7-2026-11-13.json`) nebylo provedeno: jiný základ.

| Režim | P95 (ms) | Průměr (ms) | Max (ms) |
|---|---|---|---|
| map | 21,87 | 18,14 | 35,47 |
| parking | 25,94 | 22,24 | 55,36 |
| depot | 28,33 | 24,21 | 61,78 |
| near | 36,33 | 28,57 | 67,42 |
| cab | 31,24 | 25,19 | 63,92 |
| driver | 27,08 | 22,24 | 59,01 |
| driver_fog (45 s) | 34,60 | 25,02 | 68,26 |

## Závěr vůči limitu P95 ≤ 40 ms (Galaxy Tab A7)

- **`regular` (běžný provoz): splněno ve všech 12 případech**, zima i vánoční mód, den i večer, všechny pohledy. Nejhorší P95 je 35,48 ms (vánoční mód, večer, nadhled), rezerva 4,5 ms. Vánoční mód přidává do P95 nejvíc 2,5 ms (večer v kabině).
- **`stress` (32 aut): nesplněno ve všech 12 případech** (P95 83–89 ms), s pojistkou rozlišení v činnosti. Tohle je zátěžový test, ne běžný provoz; ukazuje, že při ≈3× více vozidlech rezerva na A7 nestačí.
- Průměr a jednotlivé delší snímky jsou uvedeny zvlášť: nejdelší běžný snímek v `regular` je 183,8 ms (vánoční mód, den, kabina, jediný snímek; P99 tohoto případu je 41,7 ms). P95 není záruka každého snímku.

## Otevřené body

- Jeden běh každého profilu na tabletu; neměřil jsem opakování, takže rozdíly B − A do cca 0,6 ms nelze od šumu odlišit.
- Stress běžel s aktivní pojistkou rozlišení; pro srovnání při plném rozlišení by byl potřeba jiný profil nebo menší scéna.
- Telefon Moto G73 a PC jsou neověřené (limit 33,3 ms).
- Porovnání s předchozím `gameplay` měřením nebylo provedeno.

## Druhý krok vánočních drobností (větev `feature/vanoce-drobnosti`)

Měření 2026-12-05, Galaxy Tab A7 SM-T500, `R9TR30LB53J`, odemčený, napájený. Měřený stav: pracovní strom větve po všech úpravách druhého kroku (sněhulák, čepičky, dým, zvonění), před commitem. Profil `gameplay_christmas`, fixture `regular` s `occupied_houses = 3` (tři obydlené domky kouří, `fixture_stats` v `results.json`). Benchmark `cz.vlacky.hra.benchmark` zůstal nainstalovaný (`-KeepInstalled`). Stejný APK pro opakování přes `-ReuseInstalled`.

APK: `%TEMP%\vlacky-tablet-3d-56df04322b4c439c826a7431cb9a9504\view3d.apk`. Výsledky: `%TEMP%\vlacky-tablet-3d-412d80cf424a498aaf35405d3bdd85f9\results.json`.

Metoda je stejná jako v části výše: skutečný provoz, realtime, `regular`, 12 případů (zima A / vánoční mód B, den a večer, nadhled, kabina, řidič), 12 s měřeného intervalu po zahřátí. Pojistka rozlišení nezasáhla (`guard = 0/0` ve všech případech). Auta ujela ≈ 5 950–5 990 jednotek, vlaky 1 549,8 jednotek (ověřeno, pohyb je v každém případě).

Poznámka k průběhu: první pokus běžel současně s druhým spuštěním téhož skriptu na stejném tabletu a aplikace byla ukončena (`signal 9` z ActivityManageru, ne pád hry). Měření se proto opakovalo samostatně; tabulka níže je z opakovaného běhu.

| Scéna | Režim | P95 (ms) | Průměr (ms) | P99 (ms) | Max (ms) | Ujetí aut / vlaků | Viewport | Posouzení P95 ≤ 40 |
|---|---|---|---|---|---|---|---|---|
| regular | A zima, den, nadhled | 34,84 | 28,97 | 39,51 | 76,20 | 5 986,5 / 1 549,8 | 1280×768 | splněno |
| regular | A zima, den, kabina | 31,96 | 26,65 | 36,11 | 66,42 | 5 991,1 / 1 549,8 | 1600×960 | splněno |
| regular | A zima, den, řidič | 31,15 | 26,34 | 38,25 | 62,55 | 5 976,6 / 1 549,8 | 1280×768 | splněno |
| regular | A zima, večer, nadhled | 33,93 | 28,62 | 40,02 | 61,35 | 5 980,0 / 1 549,8 | 1280×768 | splněno |
| regular | A zima, večer, kabina | 32,27 | 26,63 | 38,08 | 66,14 | 5 982,7 / 1 549,8 | 1600×960 | splněno |
| regular | A zima, večer, řidič | 31,45 | 26,33 | 37,80 | 64,50 | 5 980,8 / 1 549,8 | 1280×768 | splněno |
| regular | B vánoční mód, den, nadhled | 35,47 | 29,41 | 40,84 | 65,49 | 5 967,1 / 1 549,8 | 1280×768 | splněno |
| regular | B vánoční mód, den, kabina | 33,40 | 28,81 | 66,94 | 223,01 | 5 814,3 / 1 549,8 | 1600×960 | splněno |
| regular | B vánoční mód, den, řidič | 34,38 | 28,24 | 39,77 | 64,76 | 5 950,6 / 1 549,8 | 1280×768 | splněno |
| regular | B vánoční mód, večer, nadhled | 36,25 | 29,98 | 41,14 | 65,55 | 5 986,9 / 1 549,8 | 1280×768 | splněno |
| regular | B vánoční mód, večer, kabina | 34,99 | 29,11 | 40,40 | 70,08 | 5 970,2 / 1 549,8 | 1600×960 | splněno |
| regular | B vánoční mód, večer, řidič | 35,70 | 28,99 | 40,61 | 67,84 | 5 948,9 / 1 549,8 | 1280×768 | splněno |

Rozdíl B − A (vánoční mód − zima), `regular`:

| Pohled | Den: ΔP95 / Δprůměr | Večer: ΔP95 / Δprůměr |
|---|---|---|
| nadhled | +0,63 / +0,45 ms | +2,33 / +1,37 ms |
| kabina | +1,44 / +2,16 ms | +2,72 / +2,48 ms |
| řidič | +3,23 / +1,90 ms | +4,26 / +2,66 ms |

Závěr vůči limitu: nejvyšší P95 ve vánočním módu je 36,25 ms (večer, nadhled), rezerva 3,75 ms. Limit P95 ≤ 40 ms je splněn ve všech šesti případech B. Největší přírůstek P95 proti zimě je 4,26 ms (řidič, večer); nejvyšší jednotlivý snímek 223 ms (B, den, kabina) je jediný a P99 toho případu je 66,9 ms, takže jde o ojedinělý výkyv, ne o trvalé zpomalení. Jeden běh na profil, nebylo opakováno měření, takže rozdíly kolem 1 ms nelze od šumu odlišit; přírůstky 3–4 ms v řidičském pohledu jsou z jediného běhu.
