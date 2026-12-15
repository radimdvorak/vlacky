# Maintenance VIII-D fáze 2 – diff manifestu po dělení `view`

Porovnání základního manifestu `check-manifest-53a7f57d.json` (revize `53a7f57dfd9036bfcb75e0642bf0895b182b94ec`) s novým manifestem `check-manifest-534af74f.json` (revize `534af74f8c84a8a9d41b3f8c8b70b2f6d5f2547f`, čistý strom, `Full` + `Performance`).

## Souhrn

- Počty kontrol: před **16 641** (16 639 pass, 2 fail), po **16 641** (16 639 pass, 2 fail), rozdíl **0**.
- Profily: 14 očekávaných rozdílů – `Full` a `UI` mají místo sady `view` všech pět nových sad (`view_core`, `view_ui`, `astronomy`, `view_models`, `view_cache`), nově přibyly profily `Astronomy` (`astronomy`) a `Performance` (`perf_timing`).
- Fixtury: 150 záznamů před, 155 po, **7 rozdílů** – jen strukturální `suite-start` (6 nových sad `view_core`, `view_ui`, `astronomy`, `view_models`, `view_cache`, `perf_timing`; chybí `suite-start|view`). Všech **136** `group-start`/`group-end` fixtur ze základního `view` má po dělení **shodný podpis** (0 rozdílů; ověřeno i pro všech 40 fixtur `astronomy`, 42 `view_core`, 36 `view_ui`, 16 `view_cache`, 2 `view_models`).
- Sady: chybí jen původní `view` (rozdělena), nových 7 položek = 5 nových sad + `perf_timing` (přesunuté časové kontroly) + přejmenované/rozdělené záznamy; změněných kontrol **0**. Nástroj vypisuje 10 101 přesunutých kontrol.
- Globální multiset bez sad: **18 chybějících, 18 nových, 0 změněných** – všech 18 dvojic je výslovně vysvětleno níže (stejné kontroly s dynamickou hodnotou v labelu; nejde o chybějící ani nový obsah).

## Výslovně vysvětlené rozdíly labelů (18 dvojic, stejné kontroly)

1. **14× `No STOP ... button can eat a chord release (@Button@NNNN)`** – dynamické ID Godot uzlu v názvu kontroly; po rozdělení do samostatných procesů se počet vytvořených uzlů před kontrolou liší (`@Button@3074…3107` → `@Button@711…744`). Všech 14 kontrol prošlo.
2. **`Zooming reshapes the LOD levels through a sliced pass without losing a tree ([5, 6, 5] -> [0, 0, 16])`** vs. **`([6, 5, 5] -> [0, 0, 16])`** – stejná kontrola `painted_view_checks.run`; pořadí úrovní LOD v měřeném vzorku je dynamické, výsledek shodný.
3. **`The 2D box-style cache stays within its limit (161)`** vs. **`(124)`** – stejná kontrola `character_lod_checks.run`; čítač naplněné cache závisí na pořadí/předchozím stavu v rámci sady, limit ani výsledek se nemění.
4. **`150 s real leap flags one unified time jump (id 131 -> 132)`** vs. **`(id 129 -> 130)`** – stejná kontrola `_time_sky_fix_checks`; běhové počitadlo skoků `_day_jump_id` závisí na pořadí kontrol; časový práh zůstal.
5. **`advanced_play: Advent plays about 70 % atmosphere and never the same piece twice in a row (70 of 100)`** vs. **`(71 of 100)`** – nesouvisí s dělením `view`; jde o stávající náhodný label v nezměněné sadě `advanced_play`, oba běhy prošly.

## Naměřené časy nových sad (`-Jobs 1`, výchozí debug headless engine)

| Sada | Kontroly | Čas | Poznámka |
|---|---:|---:|---|
| `view_core` | 714 | 55,20 s | |
| `view_ui` | 861 | 42,07 s | |
| `astronomy` | 4 369 | 49,42 s | |
| `view_models` | 4 521 | 96,41 s | `character_lod_checks.run` ~77 s, nedělitelný modul |
| `view_cache` | 177 | 26,59 s | |
| `perf_timing` | 6 | 20,15 s | 2 očekávané časové faily debug běhu |

## Profily a `Performance`

- `UI -Jobs 3`: 7 sad, 11 951 kontrol, 0 chyb, 180,5 s.
- `Astronomy -Jobs 3`: 1 sada, 4 369 kontrol, 0 chyb, 50,9 s.
- `Full -Jobs 3 -TimeoutSeconds 600` (manifestový běh): 18 sad, 16 635 kontrol, 0 chyb, 404 s. Žádná nová sada nepřekročila výchozí limit; na tomto PC překračují výchozí limit stávající `play_world` (102 s > 90 s) a `world_store` (69 s > 60 s).
- Release/export template `4.7.2.stable` je k dispozici (`windows_release_x86_64_console.exe`), ale `--headless --path . --script` odmítá: `--path was specified ... compiled without support for path overrides` (chybí `disable_path_overrides=no`). Release limity tedy na tomto stroji nebyly levně ověřeny; podmínka vhodného prostředí je exportovaný PCK/standalone release build nebo release binary s podporou path overrides. V debug běhu `perf_timing` selhaly jen dva limity závislé na sestavě (325 µs vs. 250 µs; 1015 µs vs. 1 000 µs), limity zůstaly nezměněné.
