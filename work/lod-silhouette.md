# Sjednocení siluet korun stromů mezi úrovněmi LOD — experiment

**2026-11-21**, větev `experiment/lod-silhouette` z `main` (0.19.1). Navazuje na [lod-jitter.md](lod-jitter.md) (jitter nepomohl a není součástí větve).

## 1. Modely (`tools/tree_lod_stats.gd`)

Modely `assets/models/painted/tree-lod0/1/2.res` jsou **jen koruny** (kmeny jsou zvláštní instance krychlí, které se nemění). Měřeno ze samotných vrcholů:

| Úroveň | Trojúhelníků | Rozměr koruny x × y × z | Střed x, z | Plocha obrysu shora | Plochy obrysů z bočních směrů 0°/45°/90°/135° |
|---|---|---|---|---|---|
| LOD0 | 864 | 1,872 × 1,645 × 1,268 | 0,00; 0,02 | 1,889 | 2,347 / 2,177 / 1,627 / 1,977 |
| LOD1 | 200 | 1,662 × 1,575 × 1,236 | −0,02; 0,00 | 1,637 | 1,967 / 1,795 / 1,505 / 1,795 |
| LOD2 | 36 | 1,335 × 1,680 × 1,169 | 0,00; 0,00 | 1,171 | 1,682 / 1,710 / 1,473 / 1,710 |

- Koruna je **elipsa** (v x širší než v z o 48 %), proto **jednotný koeficient ×1,40 by byl chybný**: LOD2 je v hloubce z užší jen o 8 %. Shoda jedné souřadnice AABB (1,87 / 1,66 / 1,34) tedy nestačí.
- Výška koruny a její základna se liší do 4 % (nemění se), středy jsou na ose kmene.
- Koeficienty pro shodu šířky po osách: LOD1 x ×1,126, z ×1,026; LOD2 x ×1,403, z ×1,085. Po takovém roztažení souhlasí obrysy ze všech čtyř bočních směrů s LOD0 s odchylkou do ≈ 3 % (např. LOD2 pod 0°: 1,682 × 1,403 = 2,360 vs. 2,347) a obrys shora do 6 % (LOD2: 1,783 vs. 1,889, osmiúhelník je jiný než zaoblený tvar).

## 2. Implementace (`ModelLOD._widened`, `ModelLOD.silhouette`)

- Mesh LOD1 a LOD2 se při prvním použití **zkopíruje** (`surface_get_arrays`) a vrcholy se vynásobí v x a z kolem osy kmene; sdílený načtený zdroj zůstává beze změny (kontroluje test). Výška, barvy a UV se nemění; **normály se transformují inverzně** (n.x / s, n.y, n.z / s), aby osvětlení odpovídalo novému tvaru.
- Koeficient se **počítá z AABB modelů** (`wanted.size / box.size`) a míchá `silhouette` ∈ [0, 1]: 0 = jak jsou vypečené, 1 = plná shoda šířky s LOD0.
- Úprava je jednorázová při načtení (ne při přepínání LOD); počet trojúhelníků zůstává (A7: 139 916 / 139 915 / 139 917).
- `MultiMesh.custom_aabb`: hranice háje se rozšiřují o skutečné rozměry všech tří úrovní (původní ±1 × ±0,8 jako minimum); test ověřuje, že hranice drží rozšířenou korunu.
- Nezměněno: hranice 160/60 px, hystereze ±15 %, počet i poloha stromů, kmeny, 2D, sezóny, ukládání.

## 3. Vizuální A/B (PC, `tools/lod_silhouette_capture.gd`, svět `regular`, stejné kamery, tablet-like režim)

Řádky vždy: jak vypečeno / napůl (0,5) / plně (1,0). Šířka korun podle `OUTLINE` (x × z): vypečeno LOD1 1,662 × 1,236, LOD2 1,335 × 1,169; napůl 1,767 × 1,252 a 1,604 × 1,219; plně 1,872 × 1,268 ve všech.

- [zoom-summer.jpg](lod-silhouette/zoom-summer.jpg): oddálení z 6 na 24 jednotek.
- [zoom-winter-dusk.jpg](lod-silhouette/zoom-winter-dusk.jpg): zima a soumrak ve vzdálenostech 6 a 10.
- [cab-pass.jpg](lod-silhouette/cab-pass.jpg): kabina vlaku na šesti místech trati.
- [dense-car.jpg](lod-silhouette/dense-car.jpg): hustý les ze dvou výšek a pohled z auta.

Posouzení (mé, ze statických snímků):
- **Velikost při přechodu:** šířka koruny při přechodu LOD2 → LOD1 → LOD0 je vypečeně +11 % a +20 % v ose x; napůl +6 % a +9 %; plně 0 %. Samotná struktura povrchu LOD0 zůstává (hladší LOD1/2 má méně rýh), takže po plném sjednocení zbývá jen rozdíl struktury.
- **Vzhled:** nejde o změnu tvaru ani osvětlení, jen o šířku. Při plné shodě jsou **koruny v běžném nadhledu o 40 % širší**, protože tam jsou skoro všechny stromy v LOD2 (v A7 běhu 484 z 484 v nadhledu; v kabině 471 až 494 z ≈ 485 až 510 v LOD2, ostatní LOD1, nikdy LOD0): lesy jsou plnější, se zřetelně víc překrývajícími se korunami (v [zoom-summer.jpg](lod-silhouette/zoom-summer.jpg) a [dense-car.jpg](lod-silhouette/dense-car.jpg), spodní řada). Napůl vypadá lesem podobně jako dnes, jen o málo plnější. Stíny: v tabletovém režimu jsou malované masky (nezávislé na meshi), v režimu se skutečnými stíny se stín koruny rozšíří stejně jako koruna (do šířky LOD0).
- **Pohyb** (skutečný přechod za jízdy) jsem nepozoroval, jen statické snímky stejného okamžiku.

## 4. Výkon na Galaxy Tab A7 (`-Profile lod_cost`, herní vykreslování včetně LOD, pevných 1280 × 768, pojistka vypnutá, vozidla jedou, 2 s zahřátí + 8 s měření, A B C a potom C B A)

Průměr / P95 snímku (ms), dva běhy v obráceném pořadí; počet instancí v LOD0/1/2 na konci měření:

| Svět a pohled | vypečeno | napůl (B) | plně (A) | Instance LOD0/1/2 | Trojúhelníky | Draw calls |
|---|---|---|---|---|---|---|
| `regular` nadhled | 28,0 / 36,2 | 27,8 / 35,4 | 28,3 / 35,9 | 0 / 0 / 484 | 139 916 / 915 / 917 | 269 |
| `regular` kabina | 21,2 / 24,0 | 21,1 / 24,0 | 21,4 / 24,4 | 0 / 13 / 471 | 123 614 / 756 / 672 | 156 |
| `stress` nadhled | 30,3 / 33,9 | 30,3 / 34,0 | 30,5 / 34,9 | 0 / 0 / 512 | 147 520 / 518 / 521 | 301 |
| `stress` kabina | 30,6 / 35,3 | 30,5 / 36,3 | 30,7 / **38,2** | 0 / 18 / 494 | 129 878 / 825 / 929 | 176 až 177 |

- Počty instancí i trojúhelníků se mezi variantami neliší (stejné LOD a stejné modely); mění se jen promítnutá plocha koruny.
- Průměr snímku je ve všech případech stejný v rámci šumu (±0,3 ms). **P95 plné varianty ve `stress` v kabině je o 2,9 ms vyšší (38,2 vs. 35,3, oba běhy 38,5 / 37,8 vs. 34,6 / 35,9)**, v nadhledu o 1,0 ms; napůl je to +1,0 ms v kabině (v hranici šumu) a nulový rozdíl jinde. Příčinu (větší promítnutá plocha koruny, tj. fragmenty) neprokazuji, jen že jde o opakovaný rozdíl v ocasu rozdělení.
- Předchozí pokus s profilem `tablet` (ten LOD modely nepoužívá, počty `lod_levels` byly 0) je neplatný a byl zahozen; `lod_cost` používá herní profil.

## 5. Rozhodnutí

| Varianta | Přínos | Cena | Verdikt |
|---|---|---|---|
| **A: plná shoda (1,0)** | skok šířky 0 % | P95 až +2,9 ms ve `stress` v kabině; lesy v nadhledu o 40 % širší korunou, výrazná změna vzhledu | **nepřijímat** |
| **B: napůl (0,5)** | skok šířky na polovinu (6 % / 9 % místo 11 % / 20 %) | P95 v mezích šumu (nanejvýš +1 ms); vzhled lesa jen o málo plnější | **přijmout jako výchozí** (`silhouette := 0.5`) |

Pokud se při hraní ukáže, že zbylé poskočení stále ruší, je další krok **struktura nižších LOD** (jemná vertex barevná struktura v LOD1/LOD2, aby ztráta rýh nebyla vidět), ne další zvětšování koruny. Neimplementováno.

**Omezení:** vizuální závěry jsou ze statických snímků PC; výkon je z jednoho zařízení (A7), nikoli Moto G73; P95 v kabině `stress` je blízko šumu a při hodnocení varianty A jde o jedinou odchylku, která je při opakování shodná.

## Soubory

`scripts/view3d/model_lod.gd` (`silhouette`, `_widened`, hranice háje), `tests/painted_view_checks.gd` (3 nové kontroly), `tools/tree_lod_stats.gd`, `tools/lod_silhouette_capture.gd`, profil `lod_cost` (`experiments/view3d/comparison.gd`, `tablet_entry.gd`, `tools/experiment-3d-android.ps1`), `work/lod-silhouette/*.jpg`.
