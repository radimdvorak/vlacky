# Character Art II – vizuální varianty 3D postaviček

Datum: 2026-12-07
Větev: `experiment/character-art-ii`, výchozí revize `1d22f8d`
Stav: experiment; výchozí styl zůstává **O**, takže se hra bez přepnutí nemění. Vzhled není schválený, rozhoduje uživatel.

## Cíl

Vylepšit 3D model člověka (`kind == "person"`) pro pohled z perspektivy postavičky (`FIGURE_EYE_HEIGHT.person = 0.46`) a připravit tři varianty vedle stávajícího modelu. Styl je malebný pohádkový, žádný fotorealismus, žádné externí modely ani textury.

## Varianty

### O – původní model (referenční, výchozí)

Beze změny. Zůstávají proporce, oblečení, účes, oči i vánoční čepice. Styl 0 je výchozí hodnota `RenderOptions.character_style`.

### A – jemná evoluce

- Přibližně původní proporce (výška 0,568 m proti 0,554 m u O).
- Přátelský obličej: oči s odleskem, nos, drobný třítečkový úsměv, uši, lepší účes s ofinou a kratšími sideburny.
- Oblečení: límec s tmavší linkou a klopami, pásek, světlé manžety, oddělené kalhoty od trupu, knoflíky.
- LOD 1 je levný kvádrový obrys se stejnou výškou, barvami a čepicí.

### B – pohádková figurka

- Plnější silueta: samostatné nohy, vyšší boty s podrážkou, samostatné paže, ramenní klouby, ruce, kuželovitý trup.
- Účes s přirozenější linií, mírnou asymetrií a pramenem vpředu.
- Detaily oblečení: límec, kapsička s klopou, knoflíky, pásek s přezkou.
- LOD 1 drží obrys a hlavní barvy pomocí kvádrů a nízké hlavy; LOD 2 je pětikvádrí silueta.

### C – malovaná hračka

- Vychází z B; geometrie je stejná, přibývají malované detaily do vertex barev.
- Jemné lokální stínování: tmavší spodek trupu a podpaží, světlejší ramena, přechod na rukávech a nohách, tmavší kořeny vlasů a světlejší konečky.
- Tváře: růžové líčka míchaná do vertex barev, jemný ruměnec; oči a úsměv zůstávají geometrické.
- Oblečení: linka límce, kapsa, knoflíky a přezka barvou; výraznější tváře, vlasy a oblečení.
- Bez šumu, bez lesku plastu, bez fotorealismu. Stále jeden materiál a jedna sloučená plocha.

## Technické řešení

- `scripts/view3d/render_options.gd`: `DEFAULT_CHARACTER_STYLE := 0`, `character_style: int`, kopie v `copy()`. Týká se jen člověka; králík a sněhulák styl ignorují.
- `scripts/view3d/model_lod.gd`: klíč šablony `[kind, color, lod, cap, silhouette_key, style]`, předání stylu do `CharacterModels.build`. `WorldView.signature()` obsahuje `character_style`, takže změna stylu vyvolá přestavbu.
- `scripts/view3d/world_view.gd`: `PayloadLook.style` a řetězec vzhledu obsahují styl; při změně se postava znovu vytvoří i bez změny pozice.
- `scripts/view3d/character_models.gd`: `build(..., christmas := false, style := 0)`; styl 0 volá beze změny původní `_person`. Vánoční čepice `_cap` má parametrizovaný střed, poloměr a levnější bambuli pro LOD 1; výchozí hodnoty přesně reprodukují O.
- `scripts/view3d/character_art.gd`: nové varianty A/B/C. Geometrie je procedurální (`SphereMesh`, `CylinderMesh`, `BoxMesh`, `SurfaceTool`), díly se slévají do jednoho meshe. C používá `view.vertex_material()` a `ARRAY_COLOR`; `_Merge` vertex barvy zachová. Žádný nový materiál, textura, průhlednost ani draw call.
- Chodidla zůstávají na `y = 0`, pohled +X, výška 0,568–0,580 m, oči 0,468–0,478 m. Celková šířka A 0,360 m, B/C 0,366 m proti O 0,348 m. Kotvy a transformace se mezi LOD nemění.
- Kamera z pohledu postavičky stojí ve `FIGURE_EYE_HEIGHT.person = 0.46`, tedy v úrovni očí nových modelů. Vlastní sledovaná postava se v prvním pohledu skrývá přes `set_cab_subject` (stejně jako dosud), takže hlava ani vlasy necloní výhled; ověřeno renderem `figure-eye.jpg`, kde je pozorovatel skrytý a skupina viditelná.
- Beze změny: 2D kresba, gameplay, ukládání, `world_store.VERSION`, králík a sněhulák.

## Trojúhelníky sloučeného meshe

Počty z `tools/character_art_capture.gd --measure` (jeden mesh, jedna plocha, jeden materiál). Rozpočet A/B/C: LOD 0 ≤ 2500, LOD 1 ≤ 500, LOD 2 ≤ 100, včetně čepice.

| Styl | LOD 0 bez / s čepicí | LOD 1 bez / s čepicí | LOD 2 bez / s čepicí |
|---|---:|---:|---:|
| O (referenční, neměněn) | 1944 / 2208 | 376 / 520 | 60 / 60 (bez čepice) |
| A | 1592 / 1736 | 368 / 480 | 60 / 96 |
| B | 1784 / 1928 | 368 / 480 | 60 / 96 |
| C | 1808 / 1952 | 368 / 480 | 60 / 96 |

O LOD 1 s čepicí má 520 trojúhelníků; to je původní referenční hodnota a nad rozpočtem nových variant. O se záměrně nemění.

## Draw calls a primitiva

Stejná scéna: nástupiště se šesti cestujícími, tři cestující ve vagonech, tři lidé na chodníku a jeden pozorovatel; simulace zastavená, `model_lod_enabled = true`, 960×720, MSAA 2×, Compatibility/OpenGL na PC (RTX 4060 Laptop). Měřeno z `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` a `Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME`.

| Styl | Draw calls | Primitiva ve snímku |
|---|---:|---:|
| O | 178 | 61 681 |
| A | 178 | 57 377 |
| B | 178 | 59 681 |
| C | 178 | 59 969 |

Draw calls jsou shodné; rozdíl primitiv odpovídá geometrii postav ve stejné statické scéně. Manifest: `work/benchmarks/character-art-ii-2026-12-07.json`.

## Vizuální ověření

Snímací nástroj: `tools/character_art_capture.gd`, spouštěný s oknem:

```
godot --path . --script res://tools/character_art_capture.gd -- --out=%TEMP%\vlacky-character-art-ii\raw
```

Rychlá geometrická revize bez renderu: `godot --headless --path . --script res://tools/character_art_capture.gd -- --measure`.

Snímky pro O/A/B/C se stejným světlem, kamerou, letním prostředím a barvou oblečení `cf825b`; skupiny používají barvy z `world.TRAIN_COLORS`. Surová PNG a logy jsou jen v `%TEMP%\vlacky-character-art-ii\`; v repozitáři jsou zmenšené JPG montáže:

- `work/character-art-ii/detail-front.jpg` – detail zepředu
- `work/character-art-ii/detail-three-quarter.jpg` – pohled ze tří čtvrtin
- `work/character-art-ii/detail-back.jpg` – pohled zezadu
- `work/character-art-ii/platform-group.jpg` – skupina na nástupišti
- `work/character-art-ii/wagon.jpg` – postavičky ve vagonu
- `work/character-art-ii/walkway.jpg` – postavičky na chodníku
- `work/character-art-ii/figure-eye.jpg` – pohled z očí jiné postavy ve výšce 0,46
- `work/character-art-ii/lod-compare.jpg` – LOD 0, 1, 2 vedle sebe (zleva doprava)
- `work/character-art-ii/christmas-cap.jpg` – vánoční čepice
- `work/character-art-ii/contact-sheet.jpg` – kontaktní tabule všech variant a záběrů

## LOD a stabilita

- Prahy `CHARACTER_NEAR = 70 px` a `CHARACTER_MEDIUM = 25 px` a jejich hystereze jsou beze změny.
- Výška sloučeného meshe se mezi LOD 0 a 1 nemění; LOD 2 se liší nejvýš o 0,0025 m (B/C 0,5805 proti 0,5780). Šířka LOD 2 je užší, stejně jako u O, protože obrys tvoří pět kvádrů.
- LOD 1 a 2 drží hlavní barvy: kůži, vlasy, tričko, kalhoty, boty a u vánočního režimu čepici. C si do LOD 1 a 2 nese malované stínování (u LOD 2 už jen na kalhotách; tričko zůstává přesná barva).
- Vánoční čepice sedí na nové hlavě i vlasech; u A/B/C je i na LOD 2 jako levný kvádrový klobouk (celý mesh 96 trojúhelníků), takže při přepnutí nezmizí silueta.

## Roční období

Postavy se podle dřívějšího rozhodnutí vzhledem s ročním obdobím nemění. 2D kresba zůstává beze změny. Snímky jsou v letním prostředí; vánoční čepice je samostatný režim a v zimě se nemění geometrie postavy, jen přibude čepice. Zimní varianta postav se v této studii nerenderovala.

## Testy

- `tests/run.ps1 -Suite view`: **1249 kontrol, 0 selhání** (~47 s). Nové kontroly pro styl 1–3: rozpočty, jedna plocha a jeden materiál, chodidla na zemi, výška/šířka proti O, stabilita výšky mezi LOD, přesná barva oblečení ve vertex barvách, sdílení šablon podle barvy, čepice ve všech LOD, výchozí styl 0 a beze změny O.
- `tests/run.ps1 -Suite station_placement`: **43 kontrol, 0 selhání**.
- `tests/run.ps1 -Profile Full -TimeoutSeconds 300`: **6319 kontrol, 0 selhání** (244 s). Výchozí limit 120 s u `play_traffic` a `play_roads` je na tomto stroji pod naměřenou dobou (135–146 s), proto byl pro finální běh použit `-TimeoutSeconds 300`; výchozí revize `1d22f8d` tamtéž naměřila `play_traffic` 145 s, takže jde o prostředí, ne regresi. Výchozí limity těchto dvou sad jsem neměnil.
- Časový limit sady `view` zvýšen z 60 na 150 s, protože variantní kontroly stavějí 24 meshů; `docs/dev/testing.md` upraven.

## Pozorování a otevřené body

- A je záměrně blízko O; liší se hlavně obličejem, ušima, límcem, páskem a manžetami. B a C mají výraznější, hračkovou siluetu; C je díky líčkům a malovanému stínování nejteplejší.
- Límec je poměrně široký a z některých úhlů působí jako lodní límec; paže splývají s trupem, zvlášť u A. LOD 1 a 2 jsou záměrně kvádrovité.
- Vzhled není schválený; rozhoduje uživatel.
- Tablet ani telefon nebyly měřeny. Výkon se opírá o rozpočty trojúhelníků a shodné draw calls, ne o reálné měření na zařízení.
- Autobus, loď a lavička nebyly v této studii vyrenderovány; rozměry jsou blízko O a stávající testy sedadel zůstávají zelené, ale konkrétní vizuální usazení v těchto prostředcích je neověřené.
- O LOD 1 s čepicí (520 trojúhelníků) překračuje rozpočet 500; je to původní referenční model a záměrně se neměnil.
