# Character Art II – vizuální varianty 3D postaviček

Datum: 2026-12-07
Větev: `experiment/character-art-ii`, výchozí revize `1d22f8d`
Stav: **uzavřeno, varianta C převzata jako jediný model člověka** (viz [Rozhodnutí a převzetí C](#rozhodnutí-a-převzetí-c)). Oddíly před ním jsou historie experimentu: popisují přepínač stylů O/A/B/C, který už v kódu není. Varianty O, A a B a snímací nástroj `tools/character_art_capture.gd` existují jen v historii větve, naposledy v commitu `1b6056f`.

## Cíl

Vylepšit 3D model člověka (`kind == "person"`) pro pohled z perspektivy postavičky (`FIGURE_EYE_HEIGHT.person = 0.46`) a připravit tři zřetelně odlišné směry vedle stávajícího modelu. Styl: malebný pohádkový svět, oživlé modelové kolejiště s ručně malovanými hračkami, žádný fotorealismus, žádné externí modely ani textury.

Druhé kolo opravuje nálezy z prvního: varianty A–C byly téměř stejné hranaté figurky s kvádrovým trupem, pod botami měly plochou desku, LOD 1 byl z kvádrů a LOD 2 jediný sloup bez hlavy.

## Varianty

### O – původní model (referenční, výchozí)

Beze změny: proporce, oblečení, účes, oči i vánoční čepice. Styl 0 je výchozí hodnota `RenderOptions.character_style`.

### A – jemná evoluce O

- Tvary přímo z O: oblé vejčité tělo, oblé boty, krátké oblé ruce, stejná velikost a poloha hlavy. Žádné kvádry v LOD 0.
- Přátelský obličej: oči s drobným odleskem, nos z O, malý úsměv (oblouk), ouška.
- Vlasy kryjí temeno, spánky nad ušima i zátylek; ofina z krátkých pramenů padá víc na jednu stranu (pěšinka).
- Oblečení: světlý límeček s cípky, dva knoflíky, tmavší kalhoty oddělené od košile páskem, krátké nohavice nad botami, světlé manžety.

### B – pohádková figurka

- Větší hlava (asi 40 % výšky), menší zaoblený trup ve tvaru tuniky, který se zužuje k ramenům, s lehce rozšířeným lemem.
- Samostatné krátké nohy, kulaté botičky (tmavší podrážka je jen barva, ne deska), oblé ručky mírně od těla; jedna paže je o kousek víc vpředu, takže figurka nepůsobí strnule.
- Obličej: korálkové oči s odleskem, obočí, kulatý nos, úsměv, ouška.
- Účes s viditelnou asymetrií: ofina sčesaná na jednu stranu, delší prameny a dva chomáčky na temeni (pod vánoční čepicí se chomáčky nestaví).
- Oblečení: kulatý límeček se dvěma cípky, kapsička, tři knoflíky, pásek se sponou.

### C – B jako malovaná dřevěná hračka

- Sdílí s B tělo, ruce, nohy, hlavu a vlasy; liší se malbou do vertex barev a drobnými plochými detaily místo vystouplých (oči, odlesky, líčka, léga, knoflíky). V LOD 0 má o 12 trojúhelníků víc než B, v LOD 1 a 2 stejně. Zepředu je na první pohled rozeznatelná.
- Jemné lokální stínování: tmavší spodek tuniky a podpaží, světlejší ramena, přechody na rukávech, nohavicích a botičkách, světlejší temeno a tmavší brada.
- Malované detaily: plochá oválná očka se světlým odleskem, růžová líčka s měkkým přechodem do pleti, dvoubarevné vlasy (tmavší spodek, světlejší temeno a lesklý pruh vpředu), krémový lem tuniky, manžety a límec, krémová léga vpředu, zlaté malované knoflíky a spona, krémová klopa kapsičky.
- Bez šumu, bez lesku plastu, bez fotorealismu. Stále jeden materiál a jedna sloučená plocha.

## Technické řešení

- `scripts/view3d/character_art.gd` (přepsáno): díly jsou malé procedurální meshe s vlastními vertex barvami a sdíleným `view.vertex_material()`; `pack_meshes` / `_Merge` barvy zachová, takže postava zůstává jeden mesh, jeden materiál a jeden draw call.
  - `_lathe` staví rotační plochy z profilu prstenců `[y, rx, rz, barva]` s analytickými normálami. Dva shodné sousední prstence dávají ostrý barevný předěl bez trojúhelníků navíc (pásek, lem, manžety, podrážka); `_banded` takový předěl vloží do profilu bez změny tvaru.
  - `_hair_shell` je skořepina vlasů s proměnnou linií vlasů (ofina, pěšinka, zátylek) a zastrčeným okrajem; `_tube` kreslí úsměv a obočí; `_disc` ploché malované tečky (oči, odlesky, líčka, knoflíky C) s osou po normále, aby měly kulatý obrys.
  - Styl C předává funkci `paint(bod, barva)`, která barvy přebarví; na hrudi zůstává přesná barva oblečení.
- LOD 1 používá tytéž profily: `_coarse` ponechá jen označené prstence, méně segmentů, bez drobností (knoflíky, úsměv, obočí, kapsička). LOD 2 (`_person_low`) má blok bot jako O, rotační tělo s kalhotami a košilí a kulatou hlavu s vlasy; vánoční čepice je levný šikmý kužel s bambulí.
- Vánoční čepice LOD 0 a 1 je sdílená `_cap` z O s parametry hlavy; u LOD 1 nových stylů se staví se šesti segmenty (`_christmas_cap`), O se nemění.
- Beze změny proti prvnímu kolu: `RenderOptions.character_style`, klíč šablony `ModelLOD.mesh()`, podpis přestavby, `PayloadLook`, dispatch v `character_models.gd`. Beze změny: 2D kresba, gameplay, ukládání, `world_store.VERSION`, králík a sněhulák.
- `character_style` je součástí podpisu statické přestavby (`WorldView.signature()`), takže změna stylu za běhu znamená plnou přestavbu 3D pohledu. Pro experiment je to záměr: styl se mění jen při porovnávání, ne při hraní.
- Styl platí jen s `model_lod_enabled = true`. Ve starší cestě bez LOD (`model_lod_enabled = false`) se styl ignoruje: postavy staví `actors.payload` stejně jako před experimentem (starší postava z kvádrů a koule, ne O z `character_models.gd`), takže se A–C nikdy nezobrazí.
- Chodidla na `y = 0`, pohled +X, výška 0,559 m (A) a 0,566 m (B, C) proti 0,554 m u O, šířka 0,351 m (A) a 0,334 m (B, C) proti 0,348 m.

## Trojúhelníky sloučeného meshe

Počty z `tools/character_art_capture.gd --measure` (jeden mesh, jedna plocha, sdílený vertex materiál). Rozpočet platí pro nové varianty A/B/C: LOD 0 ≤ 2500, LOD 1 ≤ 500, LOD 2 ≤ 100, včetně čepice. O LOD 1 s čepicí má původních 520 trojúhelníků a záměrně se nemění.

| Styl | LOD 0 bez / s čepicí | LOD 1 bez / s čepicí | LOD 2 bez / s čepicí |
|---|---:|---:|---:|
| O (referenční, neměněn) | 1944 / 2208 | 376 / 520 | 60 / 60 (bez čepice) |
| A | 1956 / 2100 | 352 / 424 | 72 / 95 |
| B | 2192 / 2300 | 400 / 460 | 72 / 95 |
| C | 2204 / 2312 | 400 / 460 | 72 / 95 |

Rozměry sloučeného meshe (x / výška / z, m):

| Styl | LOD 0 | LOD 1 | LOD 2 |
|---|---|---|---|
| O | 0,248 / 0,554 / 0,348 | 0,228 / 0,554 / 0,340 | 0,200 / 0,550 / 0,240 |
| A | 0,249 / 0,559 / 0,351 | 0,225 / 0,559 / 0,351 | 0,228 / 0,550 / 0,234 |
| B, C | 0,230 / 0,566 / 0,334 | 0,214 / 0,566 / 0,332 | 0,213 / 0,550 / 0,234 |

## Draw calls a primitiva

Stejná scéna pro všechny styly: nástupiště se šesti cestujícími, tři vagony s cestujícími, tři lidé na chodníku, pozorovatel, silnice s autobusem a autem (po dvou cestujících); simulace zastavená, `model_lod_enabled = true`, 960×720, MSAA 2×, Compatibility/OpenGL na PC (RTX 4060 Laptop). Měřeno z `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` a `Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME`.

| Styl | Draw calls | Primitiva ve snímku |
|---|---:|---:|
| O | 181 | 63 921 |
| A | 181 | 63 825 |
| B | 181 | 67 137 |
| C | 181 | 67 281 |

Draw calls jsou shodné; rozdíl primitiv odpovídá geometrii postav. Scéna má proti prvnímu kolu navíc silnici a vozidla, proto 181 místo 178 a čísla nejsou s prvním kolem přímo srovnatelná. Manifest: `work/benchmarks/character-art-ii-2026-12-07.json`.

## Vizuální ověření

Snímací nástroj: `tools/character_art_capture.gd`, spouštěný s oknem:

```
godot --path . --script res://tools/character_art_capture.gd -- --out=%TEMP%\vlacky-character-art-ii\raw
```

Rychlá geometrická revize bez renderu: `godot --headless --path . --script res://tools/character_art_capture.gd -- --measure`.

Snímky O/A/B/C mají stejné světlo, kameru, letní prostředí a barvy; detailní postava a skupiny používají barvy z `world.TRAIN_COLORS`, LOD tabulka barvu `cf825b`. Surová PNG a logy jsou jen v `%TEMP%\vlacky-character-art-ii\`; v repozitáři jsou zmenšené JPG montáže:

- `work/character-art-ii/contact-sheet.jpg` – kontaktní tabule všech variant a záběrů
- `work/character-art-ii/detail-face.jpg` – výřez obličeje a oblečení ze záběru zepředu
- `work/character-art-ii/detail-front.jpg` – detail zepředu
- `work/character-art-ii/detail-three-quarter.jpg` – pohled ze tří čtvrtin
- `work/character-art-ii/detail-back.jpg` – pohled zezadu
- `work/character-art-ii/platform-group.jpg` – skupina na nástupišti
- `work/character-art-ii/wagon.jpg` – postavičky ve vagonu
- `work/character-art-ii/walkway.jpg` – postavičky na chodníku
- `work/character-art-ii/figure-eye.jpg` – pohled z očí jiné postavy ve výšce 0,46
- `work/character-art-ii/bus.jpg` – cestující v autobusu
- `work/character-art-ii/car.jpg` – cestující v autě
- `work/character-art-ii/boat.jpg` – cestující na loďce (zadní lavice)
- `work/character-art-ii/lod-compare.jpg` – LOD 0, 1, 2 vedle sebe (zleva doprava)
- `work/character-art-ii/christmas-cap.jpg` – vánoční čepice

### Usazení a pohled postavičky

- Autobus, auto, vagon i loďka: v záběrech nic neprotíná karoserii, hlavy jsou pod střechou autobusu i auta, postavy na loďce stojí na zadní lavici. Ověřeno renderem, ne geometrickým testem.
- Kamera pohledu postavičky stojí ve výšce 0,46, tedy uvnitř vlastní hlavy (hlava A sahá do 0,55 m, B/C do 0,55 m). Pohled vlastní postavu skrývá vrstvou 2 (`set_cab_subject`), kamera kreslí jen vrstvu 1; snímací nástroj to vypisuje (`FIGURE_EYE … own_layers=2 camera_mask=1 hidden=true` pro všechny styly). Hlava ani vlasy proto v pohledu vidět nejsou; render `figure-eye.jpg` to potvrzuje.
- Ve snímacím nástroji se 2D svět skrývá a `WorldState.read_boats()` čte jen lodě viditelné ve stromu, proto se svět na záběr loďky dočasně zviditelní. Ve hře je svět viditelný, takže to není chyba hry.

## LOD a stabilita

- Prahy `CHARACTER_NEAR = 70 px` a `CHARACTER_MEDIUM = 25 px` a jejich hystereze jsou beze změny.
- LOD 1 má stejné oblé tvary jako LOD 0 s méně segmenty a prstenci; výška se nemění, šířka se liší nejvýš o 0,024 m.
- LOD 2 drží hlavu, tělo a boty jako O LOD 2: výška 0,550 m (proti 0,559–0,566 m u LOD 0), šířka 0,234 m (O LOD 2 má 0,240 m). Kulatá hlava se zploštělými póly nemá špičku.
- C nese stínování i do LOD 1; LOD 2 má jen tmavší spodek kalhot, košile zůstává přesná barva.
- Vánoční čepice sedí na hlavě a vlasech u všech stylů a ve všech LOD (u LOD 2 levný šikmý kužel s bambulí, 23 trojúhelníků).

## Roční období

Postavy se podle dřívějšího rozhodnutí vzhledem s ročním obdobím nemění, ve 2D ani ve 3D; 2D kresba zůstává beze změny. Snímky jsou v letním prostředí; vánoční čepice je samostatný režim a v zimě přidá jen čepici. Zima, jaro a podzim se v této studii nerenderovaly, protože se geometrie ani barvy postav nemění.

## Testy

- `tests/character_lod_checks.gd`: kontroly upravené pro novou geometrii. Přibylo: LOD 1 drží obrys LOD 0 (±0,03 m), LOD 2 má aspoň 65 % šířky LOD 0, LOD 2 má kulatou hlavu s vlasy (ne jediný sloup), pod botami LOD 0 není deska (nejnižší vrcholy leží uvnitř obrysu bot). Dál platí rozpočty, jedna plocha a jeden materiál, chodidla na zemi, výška a šířka proti O, přesná barva oblečení, sdílení šablon a čepice ve všech LOD. Po review přibyl pevný „golden“ test O: trojúhelníky, AABB a součet pozic vrcholů pro LOD 0–2 bez čepice i s ní, změřené na `1d22f8d` (větev dává stejné hodnoty). Dále test skutečného přepnutí stylu v payloadu: po `sync()` dostane člověk mesh nového stylu, králík a sněhulák si ponechají model i mesh.
- `tests/run.ps1 -Suite view`: **1261 kontrol, 0 selhání, 24,7 s**; po doplnění golden testu O a testu přepnutí stylu **1269 kontrol, 0 selhání, 23,0 s**.
- `tests/run.ps1 -Suite station_placement`: **43 kontrol, 0 selhání**.
- `tests/run.ps1 -Profile Full`: **6331 kontrol, 0 selhaných sad, 147 s** (druhý běh). První běh měl stejných 6331 kontrol bez selhané kontroly, ale sadu `track_connections` označil za selhanou kvůli hlášce Godotu při ukončení („2 resources still in use at exit“); tato sada s postavami nesouvisí a samostatně prošla dvakrát, druhý `Full` byl čistý. V `Full` trvá `view` asi 32 s.
- Doba sady `view` na stejném PC, jeden běh: `1d22f8d` 29,5 s (1142 kontrol), `ad9aee3` 26,5 s (1249 kontrol), druhé kolo 24,7 s (1261 kontrol). Variantní kontroly dobu měřitelně nezvyšují, rozdíly jsou v šumu mezi běhy. Limit sady `view` v `tests/run.ps1` je proti `main` zvýšen z 60 s na 90 s (asi trojnásobek naměřené doby); v rámci větve to znamená návrat ze 150 s z prvního kola na 90 s. `docs/dev/testing.md` je sesynchronizovaný.

## Galaxy Tab A7

Měřeno 2026-12-08 na `R9TR30LB53J` (SM-T500), APK z commitu `9a664de` (SHA-256 `1f9bd3ec…855d6`), přepínač `tools/experiment-3d-android.ps1 -CharacterStyle` (0 = O, 3 = C). Surová data: `work/benchmarks/character-art-ii-tab-a7-2026-12-08.json`.

**Metoda:** profil `gameplay` (skutečný provoz, ne pevný krok), 7 pohledů, 18 s na pohled, realtime, vsync 1. Světy `stress` (pořadí O, C, C, O) a `regular` (O, C). Každý běh s `-KeepInstalled`, APK se opakoval přes `-ReuseInstalled`. Ověřeno: vozidla jela (ujetá vzdálenost aut ~31 800–31 900 jednotek na `stress`, ~9 200 na `regular`; vlaky ~2 800 resp. ~1 590), běhy C mají `character_style` 3 a 15 šablon osob stylu 3, běhy O styl 0 a 15 šablon stylu 0.

**Tabulka** (ms, celý snímek; P95 = průměr dvou běhů u `stress`; u `regular` jeden běh na styl, rozptyl neznámý):

| Svět | Pohled | P95 O | P95 C | Rozsah P95 O (2 běhy) | Rozsah P95 C (2 běhy) | Průměr O / C | Maximum O / C |
|---|---|---:|---:|---|---|---|---|
| stress | map | 34,9 | 35,2 | 34,8–35,0 | 35,2–35,3 | 27,9 / 27,9 | 46,4 / 48,9 |
| stress | parking | 45,0 | 43,3 | 43,9–46,1 | 42,9–43,7 | 35,1 / 34,7 | 81,2 / 73,0 |
| stress | depot | 43,3 | 44,5 | 42,9–43,6 | 44,1–45,0 | 35,4 / 35,5 | 71,4 / 63,3 |
| stress | near | 44,2 | 45,2 | 43,8–44,5 | 45,0–45,4 | 36,1 / 36,2 | 71,9 / 72,1 |
| stress | cab | 48,2 | 48,3 | 47,0–49,3 | 46,0–50,5 | 37,0 / 37,0 | 94,7 / 96,1 |
| stress | driver | 49,1 | 50,1 | 46,3–51,9 | 47,2–53,0 | 37,3 / 37,4 | 75,1 / 73,8 |
| stress | driver_fog | 46,2 | 43,9 | 44,6–47,9 | 43,6–44,2 | 36,8 / 36,5 | 75,3 / 75,5 |
| regular | map | 22,0 | 21,9 | (1 běh) | (1 běh) | 18,2 / 18,2 | 32,2 / 32,1 |
| regular | parking | 25,6 | 25,7 | (1 běh) | (1 běh) | 22,1 / 22,2 | 55,9 / 55,3 |
| regular | depot | 28,1 | 28,2 | (1 běh) | (1 běh) | 24,0 / 24,1 | 53,1 / 67,6 |
| regular | near | 34,8 | 35,1 | (1 běh) | (1 běh) | 28,3 / 28,6 | 65,6 / 65,6 |
| regular | cab | 31,8 | 32,0 | (1 běh) | (1 běh) | 25,1 / 25,0 | 63,7 / 66,4 |
| regular | driver | 26,8 | 27,4 | (1 běh) | (1 běh) | 22,1 / 22,4 | 59,5 / 58,4 |
| regular | driver_fog | 33,6 | 33,9 | (1 běh) | (1 běh) | 24,8 / 24,9 | 58,5 / 83,9 |

**Draw calls a primitiva** (průměr na snímek, stejné pro O i C v každém pohledu): `stress` map 523 draw calls / 104 187 vs 104 149 primitiv; near 303 / 166 521 vs 166 666. `regular` near 260 / 158 977 vs 159 122. Draw calls se liší nejvýš o necelé 1,5 na pohled. Primitiva jsou u map a near shodná (rozdíl do 0,1 %), u pohledů s postavami v kabině a u řidiče je C o 0,3–1 % více, což odpovídá geometrii postav (2 204 proti 1 944 trojúhelníkům v LOD 0). Benchmark hlásí primitiva, ne trojúhelníky zvlášť.

**Pojistka rozlišení:** ve `stress` byla aktivní (úrovně 1–2 v oknech) u všech pohledů kromě mapy, u O i C stejně. Ve `regular` nezasáhla. Počet jednotlivých zásahů nebyl spočítán.

**Verdikt vůči limitu A7 (P95 celého snímku ≤ 40 ms):**
- `regular`: limit splněn ve všech pohledech, u O i C (nejhorší P95 35,1 ms C u `near`).
- `stress`: limit **nesplněn** u všech pohledů kromě mapy, u O i C (P95 43–50 ms).
- O proti C: rozdíly P95 v `stress` jsou do 2,3 ms (nejvíc u `parking` a `driver_fog`, kde je O vyšší) a jsou uvnitř nebo blízko rozptylu mezi opakovanými běhy stejného stylu (např. `driver` C 47,2–53,0, `parking` O 43,9–46,1). Na tabletu tedy není spolehlivě měřitelný rozdíl, který by přičítal postavám C. Ve `regular` jsou rozdíly do 0,6 ms, ale z jednoho běhu na styl, takže nejsou potvrzené.
- Průměry a maxima jsou v obou stylech srovnatelné. Dlouhé snímky (max 50–96 ms) se objevují i u O, nejsou specifické pro C.

**Otevřené body:** Moto G73 neměřen. `regular` jen jednou na styl; pro opakování a rozptyl je potřeba další běh. Nárůst C oproti O by chtěl čistší A/B v `stress` s větším počtem běhů, pokud uživatel bude chtít přesnější číslo. Limit 40 ms ve `stress` není splněn ani u původního O, takže otázka vzhledu C na tabletu se tím neměnila.

## Pozorování a otevřené body

- A je záměrně blízko O; liší se obličejem, ušima, vlasy, límečkem, páskem a kalhotami. B je menší figurka s velkou hlavou, tunikou a nožkami, C je B s malbou.
- Na loďce stojí dva cestující těsně vedle sebe; jejich ruce se mohou dotýkat. Stejné to je u O (sedadla jsou 0,27 m od sebe, postava je široká asi 0,35 m).
- Ve vagonu sedí hlava B/C o kousek níž (oči 0,437 m proti 0,455 m u O), z hlavy je nad bočnicí vidět o něco méně.
- Kapsička B je tmavší ovál a z dálky může působit jako skvrna; u C má krémovou klopu.
- Vzhled není schválený; rozhoduje uživatel.
- Galaxy Tab A7 je změřený (oddíl níže, rychlé orientační A/B). Moto G73 se neměřil. Výkon na telefonu se opírá o rozpočty trojúhelníků a shodné draw calls na PC.
- Rozpočet 500 pro LOD 1 platí pro nové varianty; O LOD 1 s čepicí má původních 520 trojúhelníků a záměrně se nemění.

## Rozhodnutí a převzetí C

Datum: 2026-12-08. Uživatel schválil variantu **C** („malovaná hračka“) výtvarně i výkonnostně. C byla doladěna a stala se jediným 3D modelem člověka (`kind == "person"`); králík, sněhulák a ostatní druhy jsou beze změny.

### Commity

| Commit | Obsah |
|---|---|
| `63c4880` | Doladění C (kapsička, hlava a krk), člověk bez LOD jako C, rozšířený snímací nástroj |
| `0ef71a6` | Snímky před a po (`work/character-art-ii/final-*.jpg`) |
| `6b1997b` | Data kontrolního měření A7; omylem obsahuje i rozpracované přejmenování a smazání nástroje, takže samotný tento commit se nesestaví |
| `1b6056f` | Oprava předchozího: strom = `0ef71a6` + data měření. **Poslední commit, kde existují O, A, B a přepínač stylů**; odtud jde spustit `tools/character_art_capture.gd` (`--styles=0,3 --tag=…`) i `-CharacterStyle` benchmarku |
| `032b017` | Produkční C: jediný model, odstraněný přepínač, nové testy |

### Doladění C

- **Kapsička:** dřív tmavší ovál (`barva.darkened(0.16)`) s krémovou klopou, z dálky tmavá skvrna. Teď jen o 6 % tmavší odstín barvy oblečení se světlým lemem a klopou (směs s `barva.lightened(0.3)`), takže funguje i pro tmavé barvy z `TRAIN_COLORS` (fialová, modrá). Jen LOD 0; LOD 1 a 2 kapsičku nemají.
- **Usazení ve vagonu:** hlava je o 14 mm výš (střed 0,454 m) na krátkém krku ve stínu brady; tvář, uši, vlasy, chomáček i čepice jdou s ní. Kotvy světa, `PayloadPose`, ukládání ani kotvy jiných druhů se nemění. Bočnice vagonu je 0,352 m nad chodidly cestujícího:

| | Oči | Hlava nad bočnicí | Oči nad bočnicí | Výška postavy |
|---|---:|---:|---:|---:|
| O (původní) | 0,455 m | 0,202 m | 0,103 m | 0,554 m |
| C před (`069f50c`) | 0,437 m | 0,214 m | 0,085 m | 0,566 m |
| C po | 0,451 m | 0,228 m | 0,099 m | 0,580 m |

- **Vozidla a pohled z očí:** autobus má nad hlavou 0,143 m volna (O 0,160 m), auto 5 mm (O 14 mm), nic neprotíná karoserii (výpočet ze snímacího nástroje i render). Loďka (zadní lavice) a nástupiště beze změny kotev, ověřeno renderem. Lavička na zahradě a hřiště renderem ověřené nejsou; kotvy se nemění a nad hlavou tam nic není, posunula se jen hlava o 14 mm. Kamera z očí (`FIGURE_EYE_HEIGHT.person` 0,46) je pořád uvnitř vlastní hlavy, vlastní model je skrytý vrstvou 2 (`hidden=true`).
- **Režim bez LOD:** s `model_lod_enabled = false` (jen diagnostické profily) se místo kvádrů z `actors.gd` kreslí sdílená šablona LOD 0 (`ModelLOD.still_person`): jeden mesh, jeden materiál na barvu, bez přepínání úrovní a bez práce za snímek navíc, s vánoční čepicí. `actors.payload` pro člověka vrací totéž (používá ho `experiments/view3d/character_capture.gd`).

### Produkční podoba

- Model člověka je v `scripts/view3d/person_model.gd` (dřív `character_art.gd`), dispatch druhů v `character_models.gd`. Odstraněno: O (`_person`, `_hair`), A, B, `RenderOptions.character_style`, položka v `WorldView.signature()`, `PayloadLook.style`, řetězec `:art`, styl v klíči šablony `ModelLOD.mesh()`, `-CharacterStyle` v `tools/experiment-3d-android.ps1`, `tablet_entry.gd` a `comparison.gd` a snímací nástroj. Geometrie i barvy produkčního modelu jsou shodné s C z `1b6056f` (stejné počty, AABB, součty vrcholů i barev).
- Formát uložení (`world_store.VERSION`), 2D kresba a gameplay beze změny.

Trojúhelníky sloučeného meshe (jeden mesh, jedna plocha, sdílený vertex materiál; rozpočet 2 500 / 500 / 100):

| LOD | bez čepice | s čepicí | rozměry x / výška / z (m) |
|---|---:|---:|---|
| 0 | 2 224 | 2 332 | 0,230 / 0,580 / 0,334 |
| 1 | 410 | 470 | 0,214 / 0,580 / 0,332 |
| 2 | 72 | 95 | 0,213 / 0,564 / 0,234 |

Proti C z `069f50c` přibylo 20 trojúhelníků v LOD 0 a 10 v LOD 1 (krk). Kreslicí volání se nemění: snímací scéna má před i po 181 draw calls, primitiv 67 621 proti 67 281 (O 63 921). Čísla jsou z logu snímacího nástroje (`--styles=3 --tag=before|after`, stejná scéna a PC jako v prvních kolech) v manifestu `work/benchmarks/character-art-ii-final-2026-12-08.json`; `character-art-ii-2026-12-07.json` obsahuje stav před doladěním.

### Snímky před a po

Stejná kamera, světlo a barvy; „před“ = C na `069f50c`, „po“ = C po doladění. Surová PNG jsou jen v `%TEMP%\vlacky-character-art-ii\`.

- `character-art-ii/final-detail.jpg` – detail zepředu a ze tří čtvrtin
- `character-art-ii/final-pocket.jpg` – výřez kapsičky zblízka a ze skupiny
- `character-art-ii/final-group-far.jpg` – skupina pěti barev zepředu z ~3,5 m (hranice LOD 0)
- `character-art-ii/final-wagon.jpg` – vagony z boku a zešikma
- `character-art-ii/final-vehicles.jpg` – autobus, auto, loďka
- `character-art-ii/final-lod.jpg` – LOD 0, 1, 2
- `character-art-ii/final-nolod.jpg` – režim bez LOD (před kvádry, po C)
- `character-art-ii/final-seasons.jpg` – C v zimě, na jaře, v létě a na podzim
- `character-art-ii/final-christmas-cap.jpg` – vánoční čepice
- `character-art-ii/final-car-cap.jpg` – vánoční čepice v autě, O (`1b6056f`) a C

### Roční období a LOD

| | Zima | Jaro | Léto | Podzim | LOD |
|---|---|---|---|---|---|
| 3D | stejný vzhled, render | stejný vzhled, render | stejný vzhled, render | stejný vzhled, render | 0/1/2, render |
| 2D | beze změny | beze změny | beze změny | beze změny | – |

Postavy podle dřívějšího rozhodnutí vzhled s obdobím nemění; sněhovou variantu nemají (mezera záměrná), v zimě o Vánocích nosí čepici. Ve všech čtyřech obdobích je C v renderu dobře čitelná, i na sněhu.

### Testy

- `tests/character_lod_checks.gd`: golden kontrola C místo O (trojúhelníky, AABB a součet vrcholů pro LOD 0–2 bez a s čepicí), rozpočty, jedna plocha a vertex materiál, chodidla na zemi, výška 0,55–0,585 m, obrys a výška napříč LOD, hlava LOD 2, boty bez desky, barva oblečení, čepice ve všech LOD, kotvy napříč LOD, sdílení šablon a nová kontrola režimu bez LOD (šablona LOD 0 včetně čepice; králík beze změny). Kontroly přepínání stylů odebrány. `tests/christmas_view_checks.gd` počítá bílé vrcholy, protože malované oči mají bílé odlesky i bez čepice.
- Fáze 1 (přepínač ještě existoval): `view` 1269 kontrol, 0 selhání, 17,9 s; `station_placement` 43 / 0; `play_traffic` 1044 / 0.
- Fáze 2: `tests/run.ps1 -Suite view` **1186 kontrol, 0 selhání, 20,4 s**; `-Suite station_placement` **43 kontrol, 0 selhání**; `-Profile Full` **6256 kontrol, 0 selhaných sad, 94,9 s** (`view` v něm 22,1 s). Limit sady `view` v `tests/run.ps1` je zpět na 60 s (asi trojnásobek), `docs/dev/testing.md` je sesynchronizovaný.

### Kontrolní měření na Galaxy Tab A7

`R9TR30LB53J`, APK z `0ef71a6` (SHA-256 `1f38fdd5…81bbaf`), `tools/experiment-3d-android.ps1 -Profile gameplay -Fixture stress`, běh C (`-CharacterStyle 3`, hned po instalaci), běh O (`-CharacterStyle 0`, `-Apk … -ReuseInstalled`) a opakování C nad stejnou instalací (skript spuštěný z dočasného worktree `1b6056f`, protože HEAD už `-CharacterStyle` nemá; baterie 92 %, 26 °C), vždy s `-KeepInstalled`. Baterie 91 %, 28 °C, nabíječka (dřívější běhy 24 °C). Ověřeno: oba běhy hlásí svůj styl a 15 šablon osob, vozidla jela (auta ~31 500–31 900 jednotek, vlaky ~2 800; `driver_fog` 75 000 / 11 800). Data: `work/benchmarks/character-art-ii-tab-a7-final-2026-12-08.json`, dřívější rozptyl O/C/C/O: `character-art-ii-tab-a7-2026-12-08.json`.

| Pohled | P95 O | P95 C | C − O | P95 C opakování | Dřív O (2 běhy) | Dřív C (2 běhy) | Průměr O / C / C opak. |
|---|---:|---:|---:|---:|---|---|---|
| map | 34,5 | 37,6 | +3,0 | 34,7 | 34,8–35,0 | 35,2–35,3 | 27,8 / 28,4 / 27,9 |
| parking | 43,0 | 43,8 | +0,7 | 43,0 | 43,9–46,1 | 42,9–43,7 | 34,9 / 35,0 / 34,5 |
| depot | 42,7 | 43,8 | +1,1 | 44,1 | 42,9–43,6 | 44,1–45,0 | 35,1 / 35,4 / 35,5 |
| near | 44,0 | 44,4 | +0,5 | 45,6 | 43,8–44,5 | 45,0–45,4 | 36,2 / 36,2 / 36,1 |
| cab | 46,7 | 46,2 | −0,5 | 46,2 | 47,0–49,3 | 46,0–50,5 | 36,8 / 36,6 / 36,9 |
| driver | 52,6 | 52,0 | −0,6 | 51,8 | 46,3–51,9 | 47,2–53,0 | 37,7 / 37,4 / 37,3 |
| driver_fog | 44,9 | 44,0 | −0,9 | 43,9 | 44,6–47,9 | 43,6–44,2 | 36,7 / 36,3 / 36,4 |

Draw calls a primitiva jsou pro O a C shodné do 1 % (např. `near` 303 / 166 524 proti 166 668). Šest pohledů je v rozptylu dřívějších běhů nebo těsně u něj. Mapa C má o 3,0 ms vyšší P95 mimo dřívější rozptyl, ale jen v prvních dvou pětisekundových oknech prvního pohledu po čerstvé instalaci (39,5 a 40,3 ms, potom 33,9 a 34,1 ms jako O). Všechny postavy jsou v mapě na LOD 2 (395 z 395), kde se C proti dřívějšku změnila jen polohou hlavy, a primitiva jsou shodná. Opakování C nad stejnou instalací má v mapě P95 34,7 ms (okna 33,1–35,6 ms, O 34,5 ms), takže **šlo o efekt prvního běhu po instalaci, ne o postavy**. Ostatní pohledy opakování jsou v rozptylu dřívějších běhů C.

### Závěr

- **C na Galaxy Tab A7 nevykazuje měřitelnou výkonnostní regresi** proti původní postavě O, ani před doladěním (O/C/C/O, `regular` O/C), ani po něm (kontrolní běh výše).
- **Moto G73 nebylo dostupné**, měření nových postaviček na telefonu je odložené (`PLAN.md`, oddíl Výkon a měření).
- **Překračování P95 40 ms ve scénářích `stress` je samostatný výkonnostní problém, který existoval už před variantou C** (O i C 43–53 ms mimo mapu; viz `PLAN.md` a `work/benchmarks/3d-gameplay-tab-a7-2026-12-07.json`).
- Drobnost: vánoční čepice v autě viditelně protíná střechu, bílá bambule vykukuje nad střechou kabiny (`character-art-ii/final-car-cap.jpg`, render zblízka a z boku). Platí to stejně už pro původní O (render na `1b6056f`), proto se neopravuje.
- Otevřené: lavička na zahradě a hřiště bez renderu; na loďce se ruce dvou cestujících mohou dotýkat jako u O.
