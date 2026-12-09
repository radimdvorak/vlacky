# Potvrzovací běh A7 z 8136f7d

Krátké ABBA potvrzení oprav VI-B1 na Galaxy Tab A7 po opravě scénářového harnesse. Nejde o plnou certifikaci; jde o ověření, že `-Scenario S2 -PeopleViews map,near` funguje na zařízení a že se B1* skutečně projeví.

- **Zařízení:** R9TR30LB53J, SM-T500 (Galaxy Tab A7), Adreno 610, Android, 1280×768.
- **APK:** `%TEMP%\vlacky-vi-b1-confirm\view3d.apk`, balíček `cz.vlacky.hra.benchmark`, HEAD `8136f7d` (před commitem výsledků).
- **Scénář:** `-Fixture regular -Scenario S2 -PeopleViews map,near`, 8 s na pohled, cooldown 20 s, pořadí **A1, B1, B2, A2**.
- **A:** `-PerfFixes O1+O2`; **B:** `-PerfFixes O1+O2+B1A+B1B+B1C+B1D`.
- **Data:** [maintenance-vi-b1-a7-confirm-2026-12-09.json](benchmarks/maintenance-vi-b1-a7-confirm-2026-12-09.json).

| Pohled | Varianta | P95 (ms) | Průměr (ms) | `main_update` (ms) | Poznámka |
|---|---|---:|---:|---:|---|
| map | A | 57,29 / 53,08 (Ø 55,19) | 47,57 | 37,42 | 1280×768, guard 0 |
| map | B | 52,90 / 53,10 (Ø 53,00) | 46,16 | 36,26 | 1280×768, guard 0 |
| near | A | 55,88 / 56,47 (Ø 56,18) | 50,25 | 42,05 | **guard 1, 1088×653** |
| near | B | 35,02 / 34,75 (Ø 34,88) | 28,60 | 15,90 | 1280×768, guard 0 |

**Interpretace:** `map` je 2D mapa, kde se B1 neuplatní; A i B jsou zde stejné. `near` je 3D pohled, kde B1 přeskočil 2D kresbu šesti hřišť, přejezdů a odpočtu. B byl přitom měřen při **vyšším rozlišení** (1280×768) než A (guard A stáhl na 1088×653), a i tak vyšel výrazně rychleji: P95 34,88 ms proti 56,18 ms, `main_update` 15,90 ms proti 42,05 ms. P95 `near` u B je pod limitem 40 ms, u A nad ním.

**Čítače B1 v `near`:** B1/B2 přeskočily 1686/1680 kreseb hřiště, 346/344 přejezdu a 116/116 odpočtu vlaku; loďka 0, protože S2 žádnou nemá. V `map` se kreslí (skipped 0).

**Video paměť:** `video_memory_bytes` není v gameplay řádku `BENCH_3D` (harness ho pro gameplay vynechává). K dispozici je `video_mem` z `BENCH_3D_PREP`: A1 141,5/137,6 MB, B1 137,3/135,3 MB, B2 137,3/135,3 MB, A2 137,3/133,4 MB (map/near). Rozdíl není čistým efektem B1, protože se mění rozlišení a guard.

**Neověřeno:** plná ABBA série, jiné scénáře S1/S3/S4, Moto G73, teplota/baterie a dlouhodobá stabilita. Zařízení mělo po celou dobu stejný režim; Family Link zůstal zapnutý.
