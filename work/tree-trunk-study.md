# Malebnější kmeny stromů ve 3D — studie

**2026-11-21**, větev `experiment/painted-tree-trunks` z `main` (`5e5354c`, `ModelLOD.silhouette = 0.5` zachováno). Louka, ploty a pole se neřešily.

## Výchozí stav a co se změnilo

`_broadleaf()` i `_conifer()` přidávaly kmen jako `_add("trunk", …)` se sdíleným `BoxMesh` (stejná krychle jako záhony; `SHAPES["trunk"] = "box"`), čtvercový průřez 0,08 (listnatý) a 0,07 (jehličnatý), výška 0,6 × výška stromu a 0,3 × výška. Barva `#85694e` s malou náhodnou variací z RNG, který se nesmí měnit. Kmeny jsou dávky `MultiMesh` po prostorových blocích.

Nově `Scenery.trunk_style`:

| Styl | Popis | Trojúhelníků na kmen |
|---|---|---|
| **0** | původní kvádr (referenční) | 12 |
| **A (1)** | jeden sdílený low-poly mesh: šest hran, tři prstence (široká patka 0,64 → 0,50 v prvních 16 % výšky, pak pozvolné zúžení na 0,42), nepravidelný obrys (±6 % poloměru po rozích, pootočení prstenců), ploché stínování, malá horní čepička; střed v počátku a výška −0,5…0,5 jako kvádr, takže funguje se stávajícími transformacemi | 30 |
| **B (2)** | totéž + barvy vrcholů (šedé násobitele): tmavší patka (0,72), světlejší vršek, odlišný odstín po stranách (0,84–1,0), bez textury a bez dalšího průchodu | 30 |

Společné pro A i B (deterministicky z polohy stromu, **mimo** RNG korun): otočení kmene kolem osy, tloušťka ±12 %, odstín ±7 % a mírný posun teple/studeně; jehličnaté mají o málo tmavší a rudější kůru. Všechny kmeny sdílejí jeden mesh a stále jednu dávku na blok: **počet draw calls se nemění**. Kmen pro `kind == "trunk"` má vlastní sdílenou geometrii; obecný `BoxMesh` (záhony) se nemění. Klíč mezipaměti scenérie obsahuje `trunk_style`.

Ověřeno materiálem: stávající tónovaný materiál (`vertex_color_use_as_albedo`) násobí barvu instance barvou vrcholu (stejně jako koruny `_two_tone`), takže nic nového se nevytvářelo.

## Vizuální A/B (PC, skutečné snímky z hry, `tools/trunk_capture.gd`)

Stejné kamery, rozmístění stromů a světlo; kmeny blízko trati a silnice jsou vybrány automaticky. Montáže (sloupce: 0 / A / B):

- [detail.jpg](tree-trunk-study/detail.jpg) a [detail-crop.jpg](tree-trunk-study/detail-crop.jpg): kmeny z kabiny, léto, podzim, zima, večer.
- [macro-base.jpg](tree-trunk-study/macro-base.jpg) a [macro.jpg](tree-trunk-study/macro.jpg): patka kmene zblízka (0,55 jednotky).
- [cab.jpg](tree-trunk-study/cab.jpg), [car.jpg](tree-trunk-study/car.jpg): kabina a auto.
- [overview.jpg](tree-trunk-study/overview.jpg): blízký a vzdálený nadhled, hustý les.
- [winter.jpg](tree-trunk-study/winter.jpg), [autumn-dusk.jpg](tree-trunk-study/autumn-dusk.jpg).

Hodnocení (mé, statické snímky):
- **Patka a obrys (zblízka):** [macro-base.jpg](tree-trunk-study/macro-base.jpg) ukazuje rozdíl: kvádr (0) je ploché obdélníkové pole s řezanou spodní hranou, A se mírně rozšiřuje u země a zužuje nahoru, B navíc tmavne u země a mění odstín po stranách. Přírodnější napojení na zem je znát, nahoře koruna navazuje beze změny (kmen končí uvnitř koruny).
- **Při hře je rozdíl jemný:** šířka kmene je 0,08 jednotky, tedy při typické vzdálenosti 3 jednotky od kabiny ≈ 17 px na tabletu 1280 × 768 a při 6 jednotkách ≈ 8 px; v nadhledu ≈ 4 px. Rozdíl mezi kvádrem, A a B je při těchto velikostech **vidět jen v kabině a z auta těsně u kmene a při blízkém zoomu**; v nadhledu a v hustém lese ([overview.jpg](tree-trunk-study/overview.jpg)) je **neznatelný**. Čitelnost kvádru ani nezhoršuje, ani nezlepšuje.
- **Roční období a večer:** kmen nemá sezónní barvu; ve všech čtyřech stavech (léto, podzim, zima, večer) odpovídá rozdíl popsanému výše, B je ve stínu a večer o něco tmavší než A (násobitele ≤ 1). Žádné ostré obrysy ani fotorealismus.
- **Příliš široké / překrývání:** kmen je o málo užší v pase než kvádr (širší jen u země); nic nepřečnívá do koruny ani do země.
- **Pruhy kůry** jsou jen jemné barevné plochy po stranách; nezvýraznil jsem je, protože ve hře by se stejně ztratily.

## Výkon na Galaxy Tab A7 (`-Profile trunk_cost`, herní vykreslování včetně LOD, pevných 1280 × 768, vozidla jedou, 2 s zahřátí + 8 s, A B C a potom C B A)

Průměr / P95 snímku (ms), počet trojúhelníků na snímek, draw calls:

| Svět a pohled | 0 box | A | B | Trojúhelníky 0 / A / B | Draw calls |
|---|---|---|---|---|---|
| `regular` nadhled | 28,0 / 35,9 | 28,4 / 36,1 | 28,2 / 36,0 | 139 915 / 151 168 / 151 167 | 269 |
| `regular` kabina | 21,4 / 24,3 | 21,5 / 24,4 | 21,5 / 24,3 | 123 716 / 128 114 / 128 110 | 156 |
| `regular` řidič | 22,6 / 25,8 | 22,7 / 25,8 | 22,9 / 26,2 | 145 714 / 152 566 / 152 575 | 248 |
| `stress` nadhled | 30,9 / 39,0* | 30,4 / 33,6 | 30,2 / 33,9 | 147 524 / 158 769 / 158 768 | 301 |
| `stress` kabina | 30,4 / 36,1 | 30,4 / 35,2 | 30,7 / 37,6 | 129 851 / 134 223 / 134 443 | 176 až 177 |
| `stress` řidič | 31,3 / 35,5 | 31,2 / 34,9 | 31,1 / 34,8 | 170 552 / 177 927 / 177 968 | 295 |

\* jeden běh s ojedinělým záhytem (44,3 ms); druhý běh 33,7.

- **Instance kmenů:** 625 ve světě `regular` (počet dávek se nemění; instancí obecného boxu je dohromady 2 944 včetně záhonů); LOD korun 0 / 0 / 484 v nadhledu, 0 / 13 / 471 v kabině, 4 / 70 / 410 u řidiče.
- Mean snímku a draw calls se nemění; počet trojúhelníků roste o 3 až 8 % (+18 trojúhelníků na kmen × 625), což je v hlavním CPU i GPU pod šumem. P95 se mezi variantami neliší nad rámec šumu (±1 ms; ve `stress` v kabině B 37,6 vs. A 35,2 vs. 0 36,1, v obou bězích B 38,4 / 36,8, ve stejné konfiguraci byl i dřív šum až 3 ms).
- Malované vs. skutečné stíny: na A7 běží malované stíny (herní režim), skutečné stíny jsem neměřil; styl kmene nemění nastavení vrhání stínů (při malovaných stínech kmen stále nevrhá stín).
- Paměť: nezměřena (rozdíl je jeden malý mesh na styl).
- **Nezměřeno:** hustý les jako samostatná fixtura (v dostupných `regular` a `stress` je jen lesní blok, který jsem pokryl nadhledem).

## Správnost

Testy (`tests/painted_view_checks.gd`, 8 nových kontrol): jednotkové normály a otočení trojúhelníků směrem od povrchu (pravidlo enginu: čelní strana je ve směru hodinových ručiček), výška přesně 1 jednotka vystředěná v počátku, šířka blízká kvádru, počet a umístění stromů se mezi styly nemění, zdrojový BoxMesh se nemění. `Full`: 2 981 kontrol, bez selhání. 2D mapa, simulace, ukládání, pravidla LOD a rozmístění se nemění (zásah je jen v 3D scenérii). AABB: mesh má vlastní rozsah (±0,62 × ±0,58), automatický rozsah `MultiMesh` ho zahrne.

## Rozhodnutí

| Varianta | Přínos | Cena | Verdikt |
|---|---|---|---|
| 0 | – | – | referenční |
| **A** | přirozenější patka a zúžení zblízka | +18 trojúhelníků na kmen, v šumu | levná, ale vypadá téměř jako B |
| **B** | totéž + tmavší patka a nenápadné odstíny stran | stejné jako A | **doporučeno** (nejvíc malebné při stejné ceně) |

**Doporučení: přijmout B** (`Scenery.trunk_style := 2` je nastaveno na větvi). Přínos je ale skromný: viditelný jen zblízka (kabina, auto, zoom), v nadhledu není znát; pokud by cena +18 trojúhelníků na kmen někdy začala vadit, A i B lze vrátit na 0 jednou hodnotou.

**Nedostatky a otevřené body:** kmeny zůstávají velmi tenké (0,08), takže jemné detaily na běžném tabletu mizí; větší vizuální rozdíl by přinesla tloušťka, ta se ale podle zadání neměnila. Větve, kořeny a různé tvary kmenů pro listnaté a jehličnaté jsem nezkoušel (víc batchů bez dostatečného přínosu). Zbylé poskočení LOD je struktura koruny, ne kmen.
