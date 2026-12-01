# HLOD vzdálených lesů – varianta v2, závěrečné ověření

**2026-11-22**, větev `experiment/forest-hlod` z `main`, draft PR #5 (od 22. 11. začleněno do `main`). Měřeno na **Galaxy Tab A7 (SM-T500)**; Moto G73 nebyl připojen, telefon tedy změřený není. Svět: uživatelova velká kopie `large-3d.world.json`, stejné kamery, provoz a fixture `stress`. Dynamická pojistka je u „skutečného hraní" zapnutá, u diagnostiky vypnutá a rozlišení pevné; u zoomu bylo rozlišení dané zařízením (1600 × 960) bez pojistky. **HLOD v2 je po začlenění výchozí** (`ModelLOD.hlod_distance = 55`, `hlod_style = 1`); `hlod_distance = 0` ho vypne pro diagnostiku a benchmark profily si hodnoty nastavují samy.

## Souhrn

Varianta **v2 (`ModelLOD.hlod_style = 1`) je vizuálně i výkonově potvrzená a od 22. 11. 2026 výchozí**; zbývá ji vyzkoušet s dítětem na tabletu a na Moto G73. Skutečné hraní po 60 s (dva běhy s opačným pořadím) na A7:

- **široký nadhled:** průměr 45,84 → **41,36 ms** (-4,48 ms, -9,8 %), P95 68,10 → 65,21, P99 80,26 → 75,84; kreslených stromů 13 014 → 5 998;
- **bližší nadhled:** 45,05 → **41,56 ms** (-3,49 ms, -7,7 %), P95 64,86 → 62,08, P99 75,95 → 70,74;
- **kabina:** 34,09 → 33,92 ms, P95 49,62 → 49,27 (v rozptylu běhů);
- rozptyl mezi dvěma běhy: průměr ≤ 0,3 ms, P95 ≤ 1 ms; P99 a maximum kolísají o jednotlivé snímky.

Přepnutí na hranici 55 jednotek **nezvyšuje snímek** nad okolní maximum: při pomalém i rychlém zoomu zůstaly snímky s přepnutím na úrovni průměru případu a pod maximem ostatních snímků. V jednom průchodu se změní 100–370 stromů (nahradí je malé koruny).

Pravidlo **`hlod_neighbors = 4` ubere v přechodové oblasti další stromy** oproti `far_thin` (6): 1 001 korun z 4 480 (22 %) se při přepnutí schová bez náhrady a 1 232 (28 %) nahradí malé stromy; obvod hájku zůstává skutečný. S `hlod_neighbors = 6` nemizí žádný strom navíc, ale kreslí se o 85 % víc skutečných stromů (10 548 místo 5 704) — úspora se tím zmenší. Není to vada, ale vědomá volba; na snímku při 56 jednotkách se neprojevuje jako díry.

Cena sestavení světa: studené sestavení **+0,57 s** (4,10 → 4,66 s), malá úprava krajiny **+0,45 s** (3,52 → 3,97 s, rozptyl velký). Z toho jen ~0,15 s jsou samotné malé stromy; **~0,43 s spotřebuje statický bake lamp, který znovu prochází všechny neprůhledné meshe včetně nových korun** (369 → 797 ms), ~0,03 s stínové masky a ~0,02 s značkování buněk.

## Co je v2

- **Obvod hájku zůstává skutečný.** Strom v buňce, kolem níž je aspoň `Scenery.hlod_neighbors` (4) z osmi buněk také les, je „vnitřní“ a v dálce ho nahradí malý low-poly strom; ostatní (okraj, mezery) si drží vlastní model včetně siluety.
- **Malé stromy** (`forest_hlod.gd`, `build_trees`): listnáč je zaoblená koruna (6 stran, 3 prstence, špička a dno, 36 trojúhelníků), jehličnan tři špičatá patra jako skutečný strom (18 trojúhelníků). Šest variant listnáče a čtyři jehličnanu, výšky, poloměry a barvy ze skutečných stromů; v zimě sněhový vrchol. Jeden neprůhledný mesh na hájek.
- **Které vnitřní stromy se kreslí:** stejné deterministické losování jako `far_thin` (`Scenery.hlod_drop = 0,7`), takže přežije stejných ~30 % stromů a při přepnutí se mění jen jejich tvar.
- **Přepínání:** práh `ModelLOD.hlod_distance = 55` jednotek, hystereze 0,9, jitter +12 % podle polohy hájku; běží v děleném `ModelLOD.update` (~4 ms na snímek) a je to jedno nastavení `visible_instance_count` plus viditelnost uzlu.
- **Oprava normál a winding** z v1 zůstává: normála každého vrcholu míří od vlastního středu koruny a winding odpovídá enginu. Test v `tests/painted_view_checks.gd`.

## Co se měřilo a jak

| Zkratka | Co to je | Rozlišení | Délka | Pojistka |
|---|---|---|---:|---|
| `play` | skutečné hraní, široký/bližší nadhled a kabina | 3D 1120 × 672 / 1360 × 816 | 60 s na případ | zapnutá |
| `fixed` | diagnostické A/B na pevném rozlišení | 1400 × 840 | 12 s na případ | vypnutá |
| `zoom` | pomalý a rychlý zoom přes 55 jednotek | 1600 × 960 | 30 s na případ | vypnutá |
| `prepare` | studené sestavení a úprava jedné buňky krajiny | — | 8 sestavení | — |

`thin70` = dnešní `main` (`Scenery.far_thin = 0,7`, bez HLOD). `trees` = v2 s prahem 55. Pořadí variant se střídá po kolech i mezi běhy. Tablet byl na nabíječce: baterie 100 → 96 %, teplota 27 → 29,5 °C, tedy bez výrazného zahřátí.

## A/B skutečného hraní (A7, 60 s, dva běhy s opačným pořadím)

Průměr dvou běhů (`forest_hlod_play` thin→trees, `forest_hlod_play_b` trees→thin). Viewport je stejný u obou variant, počet kreslicích volání a stromů z jednoho běhu.

| Pohled | Varianta | Průměr (ms) | P95 | P99 | max | Viewport | Draw calls | Stromy | Přepnutí |
|---|---|---:|---:|---:|---:|---|---:|---:|---:|
| široký | `thin70` | 45,84 | 68,10 | 80,26 | 92,4 | 1120 × 672 | 575 | 13 014 | 0 |
| široký | v2 | **41,36** | **65,21** | **75,84** | **87,7** | 1120 × 672 | 607 | 5 998 | 33 |
| bližší | `thin70` | 45,05 | 64,86 | 75,95 | 94,4 | 1120 × 672 | 462 | 13 859 | 0 |
| bližší | v2 | **41,56** | **62,08** | **70,74** | **82,1** | 1120 × 672 | 478 | 9 125 | 22 |
| kabina | `thin70` | 34,09 | 49,62 | 59,18 | 70,0 | 1360 × 816 | 257 | 14 925 | 0 |
| kabina | v2 | 33,92 | 49,27 | 57,63 | 67,9 | 1360 × 816 | 262 | 11 847 | 62 |

Trojúhelníky: široký 807 593 → 600 837, bližší 647 551 → 520 765, kabina 354 879 → 321 958.

Třetí běh se stejným nastavením (kvůli počtům změn LOD) dal široký 41,42, bližší 41,53 a kabinu 33,90 ms, tedy v rozptylu prvních dvou. **Změny LOD** (přepnutí úrovně korun) za 60 s: široký a bližší **0** (statická kamera), kabina **1 598** (`thin70`) a **1 603** (v2) — jak vlak projíždí, koruny mění úroveň; HLOD na to nemá vliv.

**Rozptyl mezi běhy** (stejná varianta, opačné pořadí): široký průměr 45,74 vs 45,94 (`thin70`) a 41,45 vs 41,27 (v2); bližší 45,17 vs 44,93 a 41,51 vs 41,60; kabina 34,13 vs 34,05 a 33,89 vs 33,94. P95 se mezi běhy liší nejvýš o 1,4 ms. **P99 a maximum nejsou stabilní** (jeden snímek navíc): `thin70` v bližším pohledu měl v jednom běhu maximum 102,8 ms, ve druhém 86,1 ms. Pro rozhodování proto platí průměr a P95; P99 se uvádí jen jako doplněk.

Kabina se v průměru nemění (rozdíl 0,17 ms), protože většina lesa je z kabiny daleko nebo mimo záběr; přepnutí se v ní ale děje (62 přepnutí za 60 s, jak se vlak pohybuje).

## Zoom přes hranici 55 jednotek (A7, 1600 × 960, 30 s)

Pomalý zoom = jeden přejezd tam a zpět za běh, rychlý = pět. Snímky se přepnutím se počítají z `hlod_switches` po jednotlivých snímcích.

| Zoom | Varianta | Průměr (ms) | P95 | P99 | max | Přepnutí | Snímků s přepnutím | max s přepnutím | průměr s přepnutím |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| pomalý | `thin70` | 53,91 | 75,66 | 85,26 | 92,2 | 0 | 0 | — | — |
| pomalý | v2 | **47,60** | **72,41** | **80,71** | **86,8** | 56 | 12 | 71,1 | 47,5 |
| rychlý | `thin70` | 53,99 | 76,78 | 84,79 | 89,8 | 0 | 0 | — | — |
| rychlý | v2 | **48,22** | **75,55** | **83,02** | **89,1** | 104 | 53 | 87,0 | 47,7 |

- **Žádná špička u přepnutí:** snímky, na kterých se přepnul hájek, mají průměr na úrovni celého případu (47–48 ms) a jejich maximum (71,1 ms pomalý, 87,0 ms rychlý) je **pod maximem ostatních snímků** (86,8 / 89,1 ms). Práce při přepnutí je jen jedno číslo `visible_instance_count` a viditelnost uzlu v už děleném LOD průchodu.
- **Změna hustoty:** největší úbytek skutečně kreslených stromů v jednom průchodu byl 112 a 181 (pomalý zoom) a 269 a 373 (rychlý) z ~12 000; uvolněné místo zaplní malé koruny. Při pomalém zoomu je změna rozložená do několika hájků, při rychlém se jich přepne víc najednou — proto je úbytek vyšší.
- **Změny LOD:** v tomto rozsahu vzdáleností (42–74 jednotek) jsou všechny koruny už v nejhrubší úrovni, takže se úroveň korun nemění (0 změn); mění se jen ředění a přepnutí hájků (56 / 104). Pop-in tedy nepochází z přepínání úrovní, ale z přepnutí hájku.
- Rozdíl proti `thin70` je daný hlavně záběrem (menší počet stromů a trojúhelníků), ne přepínáním: v2 je rychlejší i v pomalém zoomu, kde se přepíná jen dvakrát za běh.

## Pravidlo 4 vs 6 sousedů (`hlod_neighbors`)

Počty jsou koruny v LOD hájcích světa `large-3d` (4 480 korun, 3 951 lesních buněk), zjištěné na PC z flagů, které staví `Scenery._terrain`. Buňky podle počtu lesních sousedů: 2 302 „hlubokých“ (≥ 6), **1 279 v pásu (4–5)**, 370 obvodových (≤ 3).

| `hlod_neighbors` | Obvod (skutečné) | Vnitřních | Z toho malých | **Zmizí navíc** | Skryté i ředěním | Kreslené stromy (široký) | Trojúhelníky korun |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 4 (v2) | 422 | 4 058 | 1 232 | **1 001** | 1 825 | 5 704 | 42 300 |
| 5 | 902 | 3 578 | 1 085 | **668** | 1 825 | 7 424 | 36 792 |
| 6 | 1 856 | 2 624 | 799 | **0** | 1 825 | 10 548 | 26 568 |

- „Zmizí navíc“ = strom, který `thin70` v dálce ještě kreslí jako skutečný, ale v2 ho schová a malý strom za něj nedostane. Jsou to přesně stromy v pásu 4–5 sousedů s losem < 0,7 (stejné losování jako ředění), tedy jeden až dva stromy na okraji hustšího hájku.
- **S 6 sousedy nemizí nic navíc** (pás 4–5 se do vnitřku nepočítá), ale skutečných stromů se kreslí o 85 % víc a úspora trojúhelníků klesne z 26 % na 7 %. To odpovídá dřívějšímu měření v1.
- Vizuálně ([v2-transition-56.jpg](forest-hlod/v2-transition-56.jpg), nahoře `thin70`, dole v2, stejná kamera v 56 jednotkách): obrys hájků, mezery i barvy sedí; v2 má o málo plnější a kulatější koruny (malé stromy jsou širší než průměrná skutečná koruna), žádné holé plochy ani chybějící hájky. Rozdíl je vidět jen při zvětšení jako hrubší textura korun.
- **Závěr:** 4 sousedé nejsou vada, ale kompromis (větší úspora za cenu změny tvaru jedné řady stromů uvnitř obvodu). Bez důkazu viditelného problému při hraní se nemá přestavovat; kdyby dítě při zoomu vadilo mizení, je `hlod_neighbors = 5` levná páka (o 33 % méně mizejících stromů, +30 % kreslených).

## Cena sestavení světa (A7)

Dvě kola s opačným pořadím, svět `large-3d`, 8 sestavení. Studené = vyprázdněná cache regionů, úprava = změna jedné buňky krajiny.

| Případ | `thin70` (ms) | v2 (ms) | rozdíl |
|---|---:|---:|---:|
| studené sestavení | 4 133 / 4 063 | 4 683 / 4 644 | **+0,57 s (+14 %)** |
| úprava jedné buňky | 3 755 / 3 283 | 3 780 / 4 149 | **+0,45 s** (rozptyl 0,03–0,87 s) |

Rozpad studeného sestavení (druhé kolo v závorce; fáze z `WorldView.build_phases`):

| Fáze | `thin70` | v2 | rozdíl |
|---|---:|---:|---:|
| `scenery_terrain` (značkování vnitřních buněk) | 1 203 (1 218) | 1 239 (1 230) | +0,02 s |
| `ground_shadows` (obsahuje i stavbu korun) | 1 730 (1 729) | 1 888 (1 873) | +0,15 s, z toho malé stromy 0,11 s |
| `lamps` (**bake statického světla lamp**) | 536 (442) | 884 (867) | **+0,35…0,43 s** |
| `hlod_parts_ms` (seznamy kuželů/koulí) | 0 | 16 | +0,02 s |
| ostatní fáze | — | — | ±0,01 s (šum) |

Přímo měřený bake lamp (`static_lamp_light.build_ms`) je **369 → 797 ms (+0,43 s)**; na PC 72 → 167 ms, tedy stejný poměr. `static_lamp_light._visit` prochází všechny neprůhledné meshe ve `static_root` a přepočítává jim UV2 světelnými vzorky — nové koruny (37 meshů, 42 tis. trojúhelníků) jsou pro něj jen další geometrie. Stínové masky (`ground_shadows`) dělají totéž v menším.

**Odkud je ~0,7 s z dřívějšího měření:** zhruba 0,15 s stavba malých korun a seznamů, 0,02 s značkování a **0,4–0,5 s průchody přes nové koruny** (bake lamp, stínové masky), které s HLOD jinak nesouvisí. Sestavení světa je jednorázové při otevření 3D, ne za hry. Levná úprava do budoucna (nezahrnovat koruny do baku lamp a masek, jsou daleko a tmavé) by ušetřila většinu režie, ale není součástí této větve.

## Pevné rozlišení 1400 × 840 (diagnostika, 12 s)

Dvě kola s opačným pořadím, průměr:

| Pohled | Varianta | Průměr (ms) | P95 | P99 | Draw calls | Stromy | HLOD uzlů / trojúhelníků |
|---|---|---:|---:|---:|---:|---:|---:|
| široký | `thin70` | 52,55 | 82,07 | 85,07 | 575 | 13 014 | 0 |
| široký | v2 | **47,68** | **76,11** | **80,82** | 607 | 5 998 | 33 / 41 598 |
| střední | `thin70` | 51,88 | 77,10 | 82,66 | 462 | 13 859 | 0 |
| střední | v2 | **47,80** | **71,73** | **79,10** | 478 | 9 125 | 22 / 27 378 |
| blízký | `thin70` | 34,19 | 47,74 | 53,24 | 225 | 14 315 | 0 |
| blízký | v2 | 33,43 | 46,94 | 54,58 | 228 | 11 361 | 13 / 18 360 |
| kabina | `thin70` | 34,22 | 50,01 | 60,63 | 235 | 14 925 | 0 |
| kabina | v2 | 33,82 | 48,25 | 57,20 | 239 | 11 969 / 11 828 | 14–15 / 19 440–21 060 |

Čísla sedí s dřívějším měřením stejné varianty (široký 52,6 → 47,7), takže nové přístroje a countery výsledek nemění. Blízký pohled a kabina jsou v rozptylu; P99 v blízkém pohledu je u v2 o 1,3 ms horší (jeden snímek), v kabině o 3,4 ms lepší.

## Vizuální posouzení

- Čtyři období, široký a střední nadhled: [v2-wide-4seasons.jpg](forest-hlod/v2-wide-4seasons.jpg), [v2-mid-4seasons.jpg](forest-hlod/v2-mid-4seasons.jpg) — sloupce `main` | v1 | v2.
- Výřez ve středním nadhledu: [v2-detail-crop.jpg](forest-hlod/v2-detail-crop.jpg).
- Zoom 40–66 jednotek: [v2-zoom-summer.jpg](forest-hlod/v2-zoom-summer.jpg), [v2-zoom-winter.jpg](forest-hlod/v2-zoom-winter.jpg).
- Přechod v 56 jednotkách (nové): [v2-transition-56.jpg](forest-hlod/v2-transition-56.jpg) — nahoře `thin70`, dole v2; obrys, mezery i barvy sedí, koruny jsou o málo plnější.
- Oprava normál: [v2-normals-before-after.jpg](forest-hlod/v2-normals-before-after.jpg).

Pohyb při zoomu na tabletu nebyl snímaný (jen frametime a počty přepnutí); statické snímky a čísla výše ukazují, že přepnutí nezvedá snímek a nemění obrys.

## Moto G73

Telefon nebyl při tomto ověření připojen, takže **A/B na Moto G73 chybí**. Zůstává otevřené: stejné profily `forest_hlod_play`, `forest_hlod_zoom` a `forest_hlod_prepare` s `-Device <sériové číslo>`.

## Doporučení

**Začleněno do `main` jako výchozí (22. 11. 2026).** v2 splňuje vizuální podmínku i cíl plynulosti (průměr a P95 v širokém a bližším nadhledu klesly, kabina se nezhoršila) a přepnutí není vidět jako špička. Zbývá:

1. **Vyzkoušet s dítětem na tabletu** při běžném hraní: zoom kolem 55, pohyb kamery, čtyři období, večer. Kdyby změna tvaru korun vadila, `hlod_distance = 0` ji vypne.
2. **Moto G73** — stejné profily; na PowerVR se chování přepnutí a cena baku mohou lišit.
3. **Cena sestavení:** pokud bude 3D start na tabletu pomalý, vynechat koruny z baku lamp a stínových masek (odhadovaná úspora ~0,4 s, bez dopadu na obraz).
4. **`hlod_neighbors`:** zůstává 4; případná změna na 5 je levná páka, ale chce vlastní A/B a vizuální kontrolu.
5. **v1 (slité koruny)** odstranit až při samostatném úklidu, ne spolu s další změnou.
6. P99 a maximum se nezlepšují — HLOD není náhrada diagnostiky záseků.

## Reprodukce

```powershell
$world = Join-Path $env:LOCALAPPDATA 'Vlacky\benchmarks\large-3d.world.json'
# skutečné hraní, 60 s na pohled, dva běhy s opačným pořadím
.\tools\experiment-3d-android.ps1 -Device <serial> -KeepInstalled -Fixture stress `
  -WorldFile $world -Profile forest_hlod_play,forest_hlod_play_b -TimeoutSeconds 900
# zoom přes 55 jednotek (pomalý a rychlý)
.\tools\experiment-3d-android.ps1 -Device <serial> -KeepInstalled -Fixture stress `
  -WorldFile $world -Profile forest_hlod_zoom -TimeoutSeconds 900
# studené sestavení a úprava krajiny
.\tools\experiment-3d-android.ps1 -Device <serial> -KeepInstalled -Fixture stress `
  -WorldFile $world -Profile forest_hlod_prepare -TimeoutSeconds 900
# pevné rozlišení (diagnostika)
.\tools\experiment-3d-android.ps1 -Device <serial> -KeepInstalled -Fixture stress `
  -WorldFile $world -Profile forest_hlod -TimeoutSeconds 900
```

Profily `forest_hlod*` používají v2 (`hlod_style = 1`), `ModelLOD.hlod_distance = 55` a `Scenery.far_thin = 0,7`; `hlod_neighbors = 4` zůstává v kódu. Obrázky a počty na PC: `godot --path . --script res://tools/forest_hlod_probe.gd -- --world=<world.json> --out=<složka> [--seasons=summer,winter] [--variants=thin70,trees] [--neighbors=4,5,6]`.
