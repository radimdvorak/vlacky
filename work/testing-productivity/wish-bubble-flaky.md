# Flaky kontrola wish-bubble (`view_models`)

Kontrola `A wish-bubble figure keeps its mesh at index 0 and its bubble across the settle swap and LOD changes` (`tests/character_lod_checks.gd:5449`, `_walk_integration_checks`) je jediný dříve zdokumentovaný flaky nález fáze 3/review VIII-D (1× z 4 521 kontrol při měření fáze 3 a 1× ze 3 samostatných běhů review, kde spadl na `Index p_index = 1 is out of bounds` na řádcích 5441/5447).

## Reprodukce na čisté revizi

Opakované spuštění vlastnící sady na čistém stromu revize `01d30325d58cb62ec9e46038be7f9cbec43055e2` (`Dirty=false`):

```powershell
.\tests\run.ps1 -Suite view_models -Jobs 1 -TimeoutSeconds 600
```

| Běh | Kontroly | Výsledek | Čas | Poznámka |
|---|---:|---|---:|---|
| 1 | 4 521 | PASS | 96,5 s | |
| 2 | 4 521 | PASS | 97,7 s | |
| 3 | 4 521 | PASS | 97,0 s | |
| 4 | 4 521 | **FAIL** | 95,5 s | jiná kontrola: `character_lod_checks.gd:5673` (viz níže), ne wish-bubble |
| 5 | 4 521 | PASS | 94,5 s | |

Souhrn: **4/5 PASS, 1/5 FAIL**, z toho wish-bubble **0/5** (pět opakovaných běhů původní selhání nezachytilo; dřívější pozorování jsou 1× při měření fáze 3 a 1× ze 3 samostatných běhů review). Z těchto běhů neodhadujeme pravděpodobnost výskytu; mechanismus níže dokazuje deterministický probe, ne četnost. Běhy běžely na `-Jobs 1` bez jiné zátěže; JSONy a logy jsou v `%TEMP%\vlacky-flaky-wish\` (mimo repozitář).

## Příčina wish-bubble (deterministicky prokázaná)

Wish-bubble test si do světa testovací sady ručně vloží `Cargo` s `wish = "playground"` (`tests/character_lod_checks.gd:5400-5408`), nechá ho chodit (`:5419`), poté zavolá `place(..., true)` (`:5429`) a čeká na doběhnutí settle animace (`:5431-5438`). Následně načte `bubble_model` (`:5439`) a přistupuje na `bubble_model.get_child(0)` a `get_child(1)` (`:5441`, `:5448`); před závěrečnou kontrolou (`:5455`) je ještě `view.sync()` na `:5452`, ale `bubble_model` je načtený už na `:5439` a prvnímu přístupu na `:5441` žádný sync nepředchází.

Mezitím ale běží `Main._process` tohoto testovacího světa:

- `scripts/main.gd:959-968`: `_wish_clock` každých 0,4 s (i při `simulation_paused`) zavolá `_refresh_wishes()`.
- `scripts/main.gd:3432-3457`: `_refresh_wishes()` pro každé `Cargo` v `_cargo` volá `item.set_wish(_wish_for(...), size)`.
- `scripts/main.gd:3614-3621`: existující neprázdný wish se zachová jen, dokud je `item.is_moving()`; `scripts/cargo.gd:304-305` definuje `is_moving()`, a to je pravdivé jen po dobu běhu tweenu `_settle`. `place(..., true)` (`scripts/cargo.gd:494-499`) pouští tween na 0,18 s a `_route_walk` je `false`; po jeho skončení je tedy `is_moving()` false.
- `scripts/main.gd:3654-3664`: stojící figura na zemi v testovacím světě `character_lod_checks` nemá otevřené místo (playground/zahradu/dům) ani volný domov – `tests/character_lod_checks.gd:69-92` zakládá jen trať, vlak, nádraží a tři postavy – takže `_wish_for` vrátí `""`.
- `scripts/view3d/world_view.gd:2617-2664`: prázdný `pose.wish` změní styl payloadu (`:2628` obsahuje `:wish...`); starý model se zahodí (`:2637-2643`), v `:2664` se `_add_wish_bubble` zavolá jen pro neprázdný wish. Nový model má jen mesh na indexu 0 a `get_child(1)` na řádcích 5441/5447 shodí `Index p_index = 1 is out of bounds`.

Závod je v čase: 0,4s tik `_refresh_wishes` může spadnout do okna mezi koncem 0,18s settle tweenu a okamžikem, kdy settle smyčka (`:5431-5438`) po posledním `view.sync()` vyskočí. Když tik stihne proběhnout před posledním `view.sync()`, další sync přestaví model bez bubliny; když ne, test do `get_child(1)` už nesyncuje (před závěrečnou kontrolou je sice `view.sync()` na `:5452`, ale `bubble_model` je načtený už na `:5439` a první přístup na `:5441` žádný sync nepředchází) a projde. Zda se závod projeví, závisí na fázování snímků; pět opakovaných běhů výše původní selhání nezachytilo (0/5), pravděpodobnost výskytu z nich neodhadujeme. Mechanismus níže je demonstrovaný deterministickým probe.

Deterministický důkaz (dočasný skript v `%TEMP%\vlacky-wish-probe\probe.gd`, mimo repozitář, stejný scénář: prázdný svět `main.tscn`, ručně přidaný `Cargo` s `wish="playground"`, `place(..., true)`, 700 ms s běžícím `_process` a `view.sync()`):

```
PROBE initial children=2 wish='playground' spec='playground'
PROBE after tick children=1 wish='' spec=''
```

Stejný mechanismus tedy spolehlivě mění model s bublinnou (2 potomci) na model bez bubliny (1 potomek).

## Oprava (test-only, po reprodukci)

V `tests/character_lod_checks.gd` je ruční wish-bubble sekce (od založení `bubble_extra` po její `erase`/`queue_free`) obalená `world.set_process(false)` a po skončení sekce `world.set_process(true)`. Zmrazí se jen vlastní `_process` testovacího světa, který by jinak ručně vložený wish přepsal; tween settle běží dál (patří `Cargo` uzlu, ne `Main._process`). Nejde o opakování/retry ani skrytí chyby, herní kód se nemění a labely kontrol zůstávají stejné. Ověření po opravě je níže.

### Ověření po opravě

Stejný příkaz na stromě s opravou (běhy byly spuštěné před commitem opravy, proto `Dirty=true`; změna je jen v testu a dokumentaci):

| Běh po opravě | Kontroly | Výsledek | Čas |
|---|---:|---|---:|
| 1 | 4 521 | PASS | 97,5 s |
| 2 | 4 521 | PASS | 91,3 s |
| 3 | 4 521 | PASS | 92,3 s |

Souhrn po opravě: **3/3 PASS** (wish-bubble 0/3 selhání). JSONy jsou v `%TEMP%\vlacky-flaky-wish-after\`.

## Nový flaky nález ve stejném běhu

Běh 4 výše selhal na jiné kontrole v témže `_walk_integration_checks`:

`A fresh challenger cannot evict young holders; the aged farthest holder decays first and only then hands over its slot` (`tests/character_lod_checks.gd:5673`, podmínka skládá `ev_blocked`, `aged`, `ev_started`, `ev_released`, počet slotů a `ev_victim_after`). Jde o scénář stárnutí držitelů a decaye při evikaci (`:5573-5676`), který čeká na reálný čas (`MIN_HOLD_SECONDS`) a je citlivý na časování snímků. Příčinu této kontroly jsem hlouběji nezkoumal; zůstává otevřeným rizikem a může být zdrojem vzácných selhání `view_models` i po opravě wish-bubble.
