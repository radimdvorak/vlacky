# Organické barevné záplavy louky — studie

**2026-11-21**, větev `experiment/painted-meadow-organic` z `main` (`85c4118`; zachováno `ModelLOD.silhouette = 0.5` a `Scenery.trunk_style = 2`). Pole, ploty ani silnice se neřešily (další větev).

## Původní stav

`_meadow()` kreslí ve skupinách po blocích dvě věci z louky jako ploché disky: velkou **skvrnu** v každé buňce (`flatdisc`, výška −0,0185) a ve 45 % buněk **záplavu** (`_wash`, `flatdisc`, čtyři výškové úrovně −0,015…−0,006, aby se při překrytí nehádaly o hloubku; barva z pomalých vln, lesa v okolí a sezóny). Mesh `flatdisc` má 12 stran po 0,5 poloměru; v nadhledu jsou z něj vidět pravidelné dvanáctiúhelníky.

Který kód sdílí stejný mesh `flatdisc`:

| Použití | Kdy | Poznámka |
|---|---|---|
| skvrny a záplavy louky (`_meadow`, `_wash`) | vždy | předmět úpravy |
| kontaktní kotouč pod stromem (`_contact`) | jen bez malovaných stínů (PC) | zůstává kulatý |
| stínová skvrna (`blob`, přes `SHAPES`) | jen bez skutečných stínů | zůstává kulatá |

Proto louka dostala **vlastní druh instancí `wash`** s vlastním sdíleným meshem a stejným sdíleným materiálem; `flatdisc` ostatních prvků se nezměnil. Na tabletech (malované stíny) kontaktní disky vůbec nevznikají, takže nový druh nepřidává ani jednu dávku navíc.

## Varianty (`Scenery.meadow_style`)

| Styl | Obrys | Barva a hustota |
|---|---|---|
| **0** | 12 stran, kruh (referenční) | beze změny |
| **A (1)** | 16 rohů, vzdálenost od středu hladká (harmonické 2, 3 a 5; ±7 %, ±5 %, ±3 %) | beze změny |
| **B (2)** | 20 rohů, výrazněji asymetrický „kapkový“ tvar (harmonické 1 až 4; ±12 %, ±14 %, ±10 %, ±5 %) | beze změny |
| **C (3)** | tvar B | kontrast skvrn a záplav ×0,6, záplav o třetinu méně (šance 0,30 místo 0,45) |

Společné: tvar je normován tak, že nejvzdálenější roh je ve 0,5 stejně jako kruh (skvrna nepřekročí dosavadní oblast), normály nahoru, stejné čtyři výškové úrovně a stejná výška; natočení instance je u nových stylů **celých 360°** (stejné jedno náhodné číslo jako dřív, jen jiný násobek), protože asymetrický tvar odlišuje i polovičním otočením. Žádný nový shader, textura ani samostatný mesh pro každou záplavu, žádné průhledné vrstvy; náhodná sekvence květin, trávy, stromů ani staveb se nemění (záplavy mají vlastní seed; u C se jen o část záplav méně). Klíč mezipaměti scenérie obsahuje `meadow_style`.

## Vizuální A/B (PC, skutečné snímky, `tools/meadow_capture.gd`, tablet-like režim, svět `regular`)

Sloupce 0 / A / B / C, stejné kamery, světlo a sezóna:

- [summer.jpg](painted-meadow-organic/summer.jpg): vysoký a blízký nadhled, louka u lesa, u pole a u vody.
- [seasons.jpg](painted-meadow-organic/seasons.jpg): jaro, podzim, zima, večer a mlha.
- [autumn-winter.jpg](painted-meadow-organic/autumn-winter.jpg): podzim a zima zblízka, u lesa a u pole.
- [driving.jpg](painted-meadow-organic/driving.jpg): kabina vlaku a pohled z auta.
- [near-crop.jpg](painted-meadow-organic/near-crop.jpg): výřez blízkého nadhledu ve větším měřítku.

Hodnocení (mé, statické snímky):
- **Hrany záplav:** referenční kruh je v blízkém nadhledu a na podzim viditelný jako pravidelná elipsa s téměř rovným okrajem; **A** je jen mírně nepravidelný, rozdíl je znát hlavně u velkých ploch; **B** je přirozenější (asymetrický, měkčí obrys), **C** má stejný tvar, ale skvrny jsou skoro neviditelné.
- **Barevná harmonie a opakování:** barvy se nemění (stejné vlny, les, sezóna), takže harmonie je stejná jako dnes; opakování tvaru je u B menší, protože jeden asymetrický mesh s plným otočením dává víc různých obrysů než kruh.
- **Skvrnitost:** žádná varianta není skvrnitější než dnes; C je nejklidnější, ale na A7 ani zima nebo podzim skoro neukáže nic, proto ztrácí malovaný dojem.
- **Rozdíl je jemný:** velké plochy louky mají nízký kontrast (původní záměr), takže i po změně tvaru je rozdíl při normálním pohledu skromný; viditelný je hlavně v blízkém nadhledu a ve vyšším, kde je louka většina obrazu.
- Z kabiny a z auta je louka jen v pozadí a rozdíl není zřetelný.

## Výkon na Galaxy Tab A7 (`-Profile meadow_cost`, herní vykreslování včetně LOD, pevných 1280 × 768, vozidla jedou, 2 s zahřátí + 8 s, A B C D a potom D C B A)

Průměr / P95 snímku (ms), trojúhelníky, draw calls; styly 0 / A / B / C:

| Svět a pohled | 0 | A | B | C | Trojúhelníky 0 / A / B / C | Draw calls |
|---|---|---|---|---|---|---|
| `regular` nadhled | 28,2 / 35,8 | 28,1 / 35,9 | 28,0 / 35,3 | 27,6 / 35,1 | 151 166 / 151 902 / 152 638 / 152 276 | 269 |
| `regular` široký nadhled (louka zabírá obraz) | 25,0 / 30,2 | 25,8 / 32,1 | 25,2 / 31,3 | 24,5 / 28,1 | 135 639 / 136 380 / 137 113 / 136 749 | 255 |
| `regular` kabina | 21,2 / 24,3 | 21,3 / 24,5 | 21,2 / 24,2 | 21,5 / 25,7 | 128 025 až 129 344 | 155 až 156 |
| `regular` řidič | 22,9 / 26,1 | 22,7 / 25,8 | 22,5 / 25,7 | 22,6 / 25,5 | 152 622 až 153 857 | 248 |
| `stress` nadhled | 30,6 / 35,2 | 30,5 / 34,0 | 30,3 / 33,9 | 30,3 / 33,9 | 158 772 až 160 240 | 301 |
| `stress` široký nadhled | 29,9 / 33,6 | 30,0 / 34,5 | 29,9 / 33,7 | 30,0 / 34,1 | 143 321 až 144 792 | 288 |
| `stress` kabina | 30,5 / 36,6 | 30,6 / 36,0 | 30,6 / 36,9 | 31,4 / 38,4 | 134 485 až 135 602 | 176 až 179 |
| `stress` řidič | 31,3 / 35,4 | 31,3 / 35,5 | 31,4 / 35,2 | 31,4 / 35,5 | 178 008 až 179 157 | 295 |

- **Draw calls a velikost viewportu (1280 × 768) se nemění**, trojúhelníků je o 0,5 až 1,2 tisíce víc (nový mesh má 17 až 21 vrcholů místo 13), počet disků je 184 (u C 166) ve světě `regular`.
- Průměry a P95 se liší v rámci šumu (±1 ms; ojedinělé P95 `regular` široký 32,1 / 28,1 a `stress` kabina C 41,0 v jednom běhu jsou záchvěvy, druhý běh jiný). **Žádné průkazné zhoršení ani zlepšení.** Plocha pokrytých pixelů se nemění (normovaný obrys je uvnitř původního kruhu), takže i podle očekávání nevzniká žádný nový fill-rate.
- **Příprava 3D světa (CPU):** nový mesh je jednorázový a mezipaměť dává jen o jednu položku v klíči víc; neměřeno zvlášť, v mezích `meadow_count` shodný. **Dynamická pojistka** jsem pro tuto etapu neměřil zvlášť (pevný profil bez pojistky); změna nemá vliv na cenu pixelu.

## Správnost a testy

Nové kontroly (`tests/painted_view_checks.gd`): obrys směřuje nahoru (opačně než čelní strana v Godotu), nejvzdálenější roh je ve 0,5, kontaktní disky a stíny nepoužívají nový druh, počet skvrn a výzdoby louky je stejný jako s kruhem. `Full` 2 984 kontrol, bez selhání. 2D, simulace, doprava, ukládání, LOD a rozmístění se nemění.

## Rozhodnutí

| Varianta | Verdikt |
|---|---|
| 0 | referenční |
| A | zamítnuto: příliš jemná změna, rozdíl od kruhu je sotva vidět |
| **B** | **přijato** (výchozí `meadow_style := 2`): přirozenější hrany bez nákladu |
| C | zamítnuto: klidná louka ztrácí malovaný dojem a přináší jen o 10 % méně disků |

**Nedostatky:** přínos je skromný (louka je záměrně nízkokontrastní); skutečný dojem při pohybu na tabletu jsem nepozoroval; jestli se mají záplavy zvýraznit (kontrast), je výtvarná otázka na další krok.
