# Character Art IV-A – výtvarný pilot zvířátek ve 3D

Datum: 2026-12-10
Větev: `experiment/character-art-iv-animals` (výchozí revize `88e0806`, release 0.33.0)
Stav: **výtvarný pilot, neprodukční integrace.** Výchozí styl 0 je beze změny; styly A/B/C se zapínají jen instančně v experimentu.

## Cíl a rozsah

Ověřit, zda králíček, kočička a pejsek mohou vypadat jako hračky ze stejné dílny jako človíček C, a to ve třech výtvarných stupních a se skutečnými LOD. Pilot řeší jen 3D modely těchto tří druhů, přepínač stylu, cache, testy, rendery a tuto studii. Mimo rozsah zůstávají želva, srna, 2D kresba, človíčci, sněhošlápek, simulace, ukládání, animace, kamera, mobilní benchmarky a `Full`.

## Inventura současného stavu

> Sekce je záměrně prázdná; doplní ji vedoucí (původní stav O, cesty, cache, rozměry a doporučení pro integraci).

## Varianty

- **O – produkce.** Králík je `character_models.gd` `_rabbit()` s LOD 0/1/2 (2 184 / 560 / 96 trojúhelníků). Kočka a pes jdou přes `actors.gd` `payload()`: stará skládaná figurka bez LOD, 768 trojúhelníků, plovoucí uši a kvádrové nohy. Toto je referenční stav, nikoli nový model.
- **A – jednoduchá soustružená dřevěná hračka.** Oblé soustružené tvary, jeden nátěr, tečkové oči a drobný nos. Bez vnitřků uší, proužků, polštářků, tvářiček, úsměvu a bez výrazného stínování. Nejlevnější a nejčitelnější „holá“ hračka.
- **B – ručně malovaná dřevěná hračka.** Teplý nátěr, světlejší čumáček a hruď, růžové vnitřky uší, kočičí proužky na hřbetě a ocase, „M“ na čele, psí tmavší svěšené uši, oči s bílým odleskem, jemné tvářičky, polštářky tlapek a drobný úsměv. Realistické proporce.
- **C – malebnější pohádková hračka.** Větší a kulatější hlava (u králíčka 0,26 m na 0,64 m výšky, tj. ≈ 41 %; u kočky 0,23 m na 0,52 m, ≈ 44 %), větší oči, kratší a baculatější tělo i nohy, delší/u výraznější uši a ocas, silnější tvářičky. Stále hračka, ne karikatura.

Všechny čtyři varianty (O a A/B/C) mají nohy na `y = 0`, směr +X, jeden sloučený mesh, jednu plochu a jednu sdílenou neprůhlednou `view.vertex_material()`; žádné textury, shadery ani průhledné chlupy.

## Barvy

Barvy vycházejí z 2D portrétů (`scripts/character_art.gd`); 3D drží přesnou 2D barvu srsti na prostředním pásu těla a hlavy, stínování je neutrální a teplo dodává až studiový fill produktových tabulí, ne žlutý vertex tint.

| Druh | Srst | Vnitřek uší | Čumáček | Tlapky | Nos | Oči |
|---|---|---|---|---|---|---|
| králíček | `eee0c5` | `e6b6ae` (3D jemnější růžová) | `faf1df` | `faf1df` | `bf8e88` | `4d423b` |
| kočička | `c89462` | `dfb0a8` | `f1dfb9` | `ead0a1` | `a36e67` | `4d423b` |
| pejsek | `d4b184` (dřív 3D `bd9065`) | – | `f1dfbf` | `efd5aa` | `56483e` | `4d423b` |

Kočičí proužky jsou `b47a4e`, psí uši `8e6b51`, kočičí vousky `80634c`. Králíček je znovu čistě krémový: stínování je neutrální a přesná 2D barva `eee0c5` zůstává na prostředním pásu; produktové tabule mají jemný teplý studiový fill, který vrhá jen měkké vyplnění stínu. Scénické záběry a `in-game.jpg` používají skutečné světlo hry.

## Geometrie

Naměřeno `tools/character-art-iv.ps1 -Measure` (headless, měří jen stavbu šablon) na této větvi; plná data jsou v [character-art-iv-geometry-2026-12-10.json](benchmarks/character-art-iv-geometry-2026-12-10.json). Trojúhelníky jsou celého sloučeného meshe, AABB je plná velikost v metrech (délka × výška × šířka), oko je skutečný střed malovaného oka v modelu. `-Measure` vrací nenulový kód při překročení rozpočtu nebo změně produkčního králíka.

| Varianta | Druh | LOD 0 | LOD 1 | LOD 2 | AABB LOD 0 (d × v × š) | Oko (x, y; z ±) |
|---|---:|---:|---:|---:|---|---|
| O | králíček | 2 184 | 560 | 96 | 0,631 × 0,669 × 0,268 | 0,274, 0,390; ±0,065 |
| O | kočička | 768 | – | – | 0,494 × 0,565 × 0,250 | 0,290, 0,380; ±0,060 |
| O | pejsek | 768 | – | – | 0,494 × 0,565 × 0,250 | 0,290, 0,380; ±0,060 |
| A | králíček | 1 488 | 360 | 80 | 0,311 × 0,585 × 0,385 | 0,182, 0,343; ±0,035 |
| A | kočička | 1 516 | 436 | 100 | 0,490 × 0,516 × 0,180 | 0,212, 0,358; ±0,035 |
| A | pejsek | 1 552 | 426 | 100 | 0,467 × 0,385 × 0,245 | 0,238, 0,303; ±0,035 |
| B | králíček | 2 122 | 478 | 80 | 0,330 × 0,587 × 0,378 | 0,182, 0,343; ±0,035 |
| B | kočička | 2 294 | 496 | 100 | 0,495 × 0,516 × 0,178 | 0,212, 0,358; ±0,035 |
| B | pejsek | 2 190 | 486 | 100 | 0,482 × 0,385 × 0,249 | 0,238, 0,303; ±0,035 |
| C | králíček | 2 066 | 478 | 80 | 0,354 × 0,640 × 0,393 | 0,214, 0,358; ±0,035 |
| C | kočička | 2 294 | 496 | 100 | 0,519 × 0,523 × 0,208 | 0,228, 0,338; ±0,035 |
| C | pejsek | 2 190 | 486 | 100 | 0,504 × 0,390 × 0,284 | 0,259, 0,293; ±0,035 |

- **Rozpočty:** LOD 0 ≤ 2 500, LOD 1 ≤ 500, LOD 2 ≤ 100; vše prošlo. LOD 0 je nejvýš 2 294 (B/C kočka), LOD 1 nejvýš 496 (B/C kočka), LOD 2 100 (kočka a pes). Králíček C má LOD 0 2 066, protože kratší tělo ubralo pásy; hlava je větší, ale segmenty stejné.
- **Stabilita:** výška mezi LOD se mění nejvýš o 0,02 m (králíček C 0,640 → 0,620); délka nejvýš o 0,057 m (pejsek B 0,482 → 0,425) a šířka nejvýš o 0,06 m. Test povoluje u zvířátek délku 0,09 a šířku 0,06; LOD 2 záměrně zkracuje čumák a zjednodušuje ocas.
- **Půdorys:** sedící králíček je kratší (0,31–0,35) a širší (0,38–0,39) než stojící O (0,63 × 0,27), protože sedí na zadních. Kočka je štíhlejší a vyšší (0,52), pes nižší a baculatější (0,39); to je výtvarný záměr.
- **Oči:** hodnota pro kameru z očí v IV-B. Stávající `FIGURE_EYE_HEIGHT` (`rabbit 0.38`, `cat 0.30`, `dog 0.30`) sedí jen přibližně; nové modely mají oko výš 0,303–0,358 a vpředu 0,18–0,26. Kamera v `view_mode.gd` je `origin + UP * výška` bez dopředného posunu, takže v IV-B je potřeba přidat i dopředný posun na x modelu.
- **Jeden mesh, jedna plocha, jedna plocha materiálu** u všech řádků; `material == view.vertex_material()`; `min_y = 0,0000`.

## Implementace

- `RenderOptions.animal_style` (výchozí `DEFAULT_ANIMAL_STYLE = 0`) je instanční volba; `copy()` ji přenáší. `WorldView.set_animal_style()` ji jednorázově přečte do cached intu a předá `ModelLOD`; herní smyčka už volby nečte ani neomezuje. Žádná globální mutable proměnná.
- `ModelLOD.mesh()` pro cached styl ≠ 0 pustí králíčka, kočku i psa přes `CharacterModels.build(..., animal_style)`; klíč cache je `[druh, WHITE, LOD, false, 0.0, styl]`, barva cestujícího se ignoruje. Styl 0 zachovává původní klíč i původní cesty (králík `_rabbit`, kočka/pes `actors.payload`).
- `WorldView` rozšiřuje jen whitelisty a style string (`:animalN`); `PayloadLook.animal_style` zajistí přestavbu při přepnutí stylu. V `_sync_payloads` je u stylu 0 jen levné porovnání cached intu, žádné čtení `RenderOptions`. Turtle a deer zůstávají beze změny.
- `ModelLOD.character()` uloží nominální výšku na uzel při vzniku (králík 0,62, kočka 0,50, pes 0,47 m pro styl ≠ 0; původních 0,68 m pro králíka ve stylu 0). `_head` ji jen přečte z metadat; nevolá žádnou stylovou funkci ani nečte volby pro každou LOD postavu.
- `animal_model.gd` je jeden modul s parametry A/B/C, ne tři kopie: společné lathe/ellipsoid/sweep pomocníky, malování do vertex barev, zakulacené nohy s tlapkovými bulby a polštářky, sedící králíček (velké zadní běhy, malé přední tlapky, nakloněné tělo), kočičí proužky, „M“, hruď, psí široký čumák a svěšené uši. B/C LOD 0 používá 36 segmentů a 11 dělení hlavy, 28/9 těla; A 32/10 a 24/8; LOD 1 B/C 14/4 a 10/4, A 12/4 a 9/4; LOD 2 5/4.
- Králíčkův ocas je koule z větší části zapuštěná do zádě: zepředu/z boku nepůsobí jako plovoucí míč, zezadu je vidět světlý oblý cíp. Uši B/C jsou krátké zakřivené čepele s růžovou vnitřní plochou; A má jednoduchý soustružený kužel.
- Studiový fill v capture nástroji je jen pro produktové tabule (teplý, bez stínu), stejný pro O/A/B/C; scény, roční období a `in-game.jpg` používají skutečné světlo hry.

## Rendery

Surová PNG jsou jen v `%TEMP%\vlacky-character-art-iv\raw\`; v repozitáři jsou zmenšené JPG v `work/character-art-iv/`. Všechny 3D záběry mají `view.model_lod_enabled = true`, stejnou kameru a měřítko pro O/A/B/C, léto.

- [contact-O.jpg](character-art-iv/contact-O.jpg) – O, řádky druhy, sloupce pohledy (zepředu, z boku, tříčtvrtě, zezadu, detail obličeje, herní nadhled)
- [contact-A.jpg](character-art-iv/contact-A.jpg) – A, stejná tabule
- [contact-B.jpg](character-art-iv/contact-B.jpg) – B, stejná tabule
- [contact-C.jpg](character-art-iv/contact-C.jpg) – C, stejná tabule
- [lod-compare.jpg](character-art-iv/lod-compare.jpg) – LOD 0/1/2 pro králíčka, kočku a psa ve variantách A/B/C
- [lineup.jpg](character-art-iv/lineup.jpg) – človíček C vedle králíčka, kočky a psa ve všech variantách, stejné měřítko; teplý studiový fill
- [in-game.jpg](character-art-iv/in-game.jpg) – O/A/B/C na stejném chodníku se třemi současnými človíčky, skutečné herní světlo a běžný herní nadhled
- [scenes.jpg](character-art-iv/scenes.jpg) – zvířátka s človíčky na chodníku, u domku, v zahradě
- [seasons.jpg](character-art-iv/seasons.jpg) – jaro, léto, podzim, zima; geometrie i barvy zvířátek se nemění
- [2d-portraits.jpg](character-art-iv/2d-portraits.jpg) – referenční 2D portréty tří druhů

## Testy

- `.\tests\run.ps1 -Suite view`: **2 288 kontrol, 0 selhání, 22,70 s**.
- `.\tests\run.ps1 -Profile UI`: **3 515 kontrol, 0 selhání, 23,57 s** (`world_input` 257, `building` 970, `view` 2 288).
- Nové kontroly v `tests/character_lod_checks.gd`: styl 0 = přesně 2 184/560/96 a stará cesta kočky/psa; pro každý styl × druh × LOD rozpočty, jedna plocha + sdílený materiál, nohy na `y = 0`, barva srsti, stabilní výška/obrys, klesající trojúhelníky, ignorovaná barva cestujícího a shoda středu oka s geometrií očního disku (x, y i z). Přepnutí stylu zachová kotvu i aktuální LOD, každý styl má vlastní šablonu a reset světa zvířecí šablony uvolní.
- Geometrii a časy stavby šablon vypisuje `tools/character-art-iv.ps1 -Measure` (headless, bez okna; nenulový kód při překročení rozpočtu nebo změně produkčního králíka); capture běží přes `tools/character-art-iv.ps1` nebo přímo `godot --path . --script res://tools/character_art_iv_capture.gd -- --out=...`.

## Roční období a LOD

| | Zima | Jaro | Léto | Podzim | LOD |
|---|---|---|---|---|---|
| 3D | stejná geometrie a barvy, render | stejné, render | stejné, render | stejné, render | 0/1/2, render |
| 2D | stejná kresba, náhled | stejná | stejná | stejná | – |

Zvířátka nejsou sezónní objekty; sníh řeší krajina. [seasons.jpg](character-art-iv/seasons.jpg) je skutečný render všech čtyř období. Zimní krémový králíček splývá se sněhem, což je vědomé omezení palety, ne chyba geometrie.

## Rizika a otevřené body

- **Není produkční integrace.** Přepínač je jen experiment; styl ≠ 0 není v žádném herním UI ani v uloženém světě.
- **Přepnutí stylu za běhu** znovu staví payloady. `character()` staví tři LOD synchronně (řádově 2–3 ms na druh, na PC); při přepnutí všech tří druhů může vzniknout jeden delší snímek. Prebuild při stavbě světa pokrývá jen druhy přítomné v daném stylu.
- **Kotva 0,04 m.** Běžný pozemní payload stojí 4 cm nad zemí; u tenkých nohou je to v renderu vidět (chodník, zahrada). Model má nohy na `y = 0`; integrace bude potřebovat druhovou výšku kotvy nebo srovnání s človíčkem.
- **Kamera z očí.** Stávající výšky 0,38/0,30/0,30 neodpovídají novým očím: králík 0,343 (B) / 0,358 (C), kočka 0,358 (B) / 0,338 (C), pes 0,303 (B) / 0,293 (C). V IV-B je potřeba nastavit výšku i dopředný posun; pilot kameru nemění.
- **LOD 1 je těsně pod stropem** (kočka 496/500, pes 486/500, králík 478/500). Další detail už vyžaduje ubrat segmenty jinde.
- **LOD 2 nemá obličej**; druh nese hlava, uši, tělo a ocas. Je to záměr pro vzdálenost, ne portrét.
- **Vozidla.** Výšky jsou nižší než O (králík 0,64 vs 0,669, kočka 0,52 vs 0,565, pes 0,39 vs 0,565), takže strop autobusu/auta se zlepšuje; konkrétní vůle nebyla v tomto pilotu renderem změřena. Sedící králíček je širší (0,39) než O (0,27), což může být těsné mezi cestujícími.
- **Výkon na zařízeních** nebyl měřen (mimo rozsah); jde o stejný jeden mesh a jeden draw call na zvíře, ale LOD 0 má 2,1–2,3 k trojúhelníků.
- **Barva králíčka** je krémová; přesná 2D barva `eee0c5` zůstává na prostředním pásu a stínování je neutrální. Teplý nádech produktových tabulí dává studiový fill; pokud bude králík v konkrétní scéně působit šedě, je to věc světla scény, ne modelu.
- **Roční období:** modely se nemění, ověřeno renderem; 2D portrét je jedna kresba pro všechna období.
- **Vánoce, sníh, lidé, želva a srna** nejsou v pilotu měněny.

## Návrh varianty

Doporučuji **C** pro dětskou hru: výrazně větší hlava a oči, kratší baculaté tělo a výrazné uši/ocas působí jako pohádková hračka a dobře ladí s človíčkem C. Cena zůstává rozumná: LOD 0 2,1–2,3 k trojúhelníků, LOD 1 478–496, LOD 2 80–100, jeden mesh a jedna plocha. **B** je konzervativnější volba pro scénu, kde má být hlava blíž realistickým proporcím; **A** je nejlevnější a nejčitelnější holá hračka pro nejmenší nebo pro velké davy. Konečné posouzení vzhledu je na uživateli.

## Soubory

`scripts/view3d/animal_model.gd` (nový), `scripts/view3d/render_options.gd`, `scripts/view3d/character_models.gd`, `scripts/view3d/model_lod.gd`, `scripts/view3d/world_view.gd`, `tests/character_lod_checks.gd`, `tools/character_art_iv_capture.gd`, `tools/character_art_iv_board.gd`, `tools/character_art_iv_2d.gd`, `tools/character-art-iv.ps1`, `work/character-art-iv.md`, `work/character-art-iv/`, `work/benchmarks/character-art-iv-geometry-2026-12-10.json`, `work/INDEX.md`.
