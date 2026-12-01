# Cena mlhy ve 3D — Galaxy Tab A7

**2026-11-21**, `main` po 0.19.0. Compatibility/OpenGL ES, Adreno 610, svět `regular`, pohled řidiče auta, pevných 1280 × 768, pojistka rozlišení vypnutá, vozidla jedou, 12 s měření, každá varianta 2× (profil `fog_cost`, `-Profile fog_cost`). Nic z níže uvedeného nebylo přijato do hry; data v `%TEMP%\rc\fog*.json`.

## Jak mlha vzniká

`WorldView._sync_environment` zapíná exponenciální mlhu enginu (`Environment.fog_*`, hustota 0,025, barva obzoru, působí i na oblohu). V Compatibility ji počítají shadery materiálů. Vzdálená krajina do obzoru mizí už bez ní (barvy vrcholů, `HORIZON_*`), mlha je jen pro počasí. Masky stínů mají vlastní ruční mlhu (`ground_shadows.gd`).

## Výsledky (průměr / P95 snímku, ms)

| Varianta | Průměr | P95 | Poznámka |
|---|---|---|---|
| bez mlhy (jasno) | 21,5 | 23,7 | |
| **mlha** | **29,5–30,4** | **38,9–40,6** | **+8…9 ms, P95 +15…17** |
| mlha, ale `Environment.fog_enabled = false` | 21,3–21,5 | 23,7–23,8 | cena je celá z mlhy prostředí, ne z počasí (částice, masky, CPU hry) |
| kratší dohled (kamera `far` 250 → 120) | 29,2 | 39,1 | beze změny: svět je malý a celý uvnitř |
| bez trávy a květin | 30,2 | 40,1 | beze změny |
| hustota 0,001 místo 0,025 | 29,7 | 39,5 | **beze změny: cena nezávisí na hustotě** |
| mlha jiného typu (lineární hloubková) | 30,6 | 40,1 | beze změny |
| mlha bez působení na oblohu | 30,2 | 39,1 | beze změny |
| masky bez vlastní mlhy | 29,6 | 38,3 | beze změny |
| **rozlišení 85 % stran** | 25,5 | 32,2 | **−4,0 / −6,7** |
| **rozlišení 70 % stran** | 21,7 | 24,7 | **cena mlhy zmizí** |
| `disable_fog` na sdílených materiálech instancí | 27,7 | 36,5 | −2,0 / −3,0 |
| `disable_fog` na velkých plochách (> 30 jednotek) | 24,7 | 31,2 | −5,0 / −8,3 |
| `disable_fog` na všem malém (vozidla, domky, MultiMesh) | 21,6 | 23,9 | **cena zmizí** |
| překryv 45 % barvou obzoru místo mlhy | 21,6 | 23,8 | +0,1 ms, ale není to mlha (viz níže) |

Rozdíly pod ≈ 1,5 ms nejsou věrohodné (viz [gpu-cost.md](gpu-cost.md)).

## Závěry

1. **Cena mlhy je strukturální**: nezávisí na hustotě, typu ani oblohy a je skoro celá v „malých“ objektech (vozidla, domky, instance vegetace), ne ve velké zemi. Proč přesně, neznám (podezření: varianty shaderů a stavy při zapnuté mlze na Adreno 610); to je hypotéza, neměřeno.
2. **Dohled a vynechání drobných detailů nepomáhají** (svět je malý, detaily nejsou úzké místo).
3. **Jediná prokazatelná páka je počet pixelů**: při 70 % stran odpadne celá cena mlhy, při 85 % zhruba polovina.
4. **Překryv místo mlhy enginu** (jedna průhledná vrstva) je levný, ale zamítnut: vypočtená mlha podle roviny země zakryje vše nad obzorem (domy, stromy, vozidla), stejnoměrný překryv nemá hloubku. Bez hloubky objektů to správně nejde.

## Vizuální srovnání (PC, `tools/fog_capture.gd`)

Stejná scéna, simulace pozastavena, mlha při plném rozlišení a při 70 % stran, tři pohledy: průměrný rozdíl 0,99 / 0,29 / 0,13 z 255 (řidič / blízký nadhled / daleký nadhled), největší rozdíly na hranách. Prohlédnutý snímek řidiče při 70 % je jen o málo měkčí na hranách domů a stromu; mlha skrývá detail, takže pokles ostrosti je méně znát než v jasném počasí. Jde o porovnání statických snímků na PC; pohyb a skutečné zobrazení na tabletu nebyly posouzeny.

## Doporučení

Pojistka rozlišení má na slabém GPU rozpočet 40 ms (`guard_budget`), proto v mlze nezasáhne, dokud P95 nepřekročí 40 ms (A7 `gameplay` řidič v mlze: 40,0 ms, guard 0). Nejmenší bezpečná úprava je v mlze začínat na ≈ 85 % rozlišení (u A7 P95 ≈ 32 ms) nebo zpřísnit rozpočet. Neprovedeno, čeká na rozhodnutí.

## Přijato (0.19.1)

Na Androidu se v mlze používá 85 % rozlišení (`ViewMode.FOG_FACTOR`). A7, `gameplay`, řidič v mlze: P95 **40,0 → 33,3 ms**, průměr 29,6 → 25,4 ms, viewport 1088 × 653 (dřív 1280 × 768). Ostatní pohledy beze změny. Moto G73 neměřeno. `Full` 2 973 kontrol, smoke 3D 143 kontrol, bez selhání.

## Ověření na Moto G73 (kabel, verze 0.19.1, `gameplay`, pojistka běží)

P95 před (0.19.0, jeden běh) → po (ms), `regular` / `stress`: mapa 19,5 → 19,7 / 23,2 → 22,7; parkoviště 31,2 → 31,5 / 28,3 → 30,7; depo 33,9 → 32,8 / 33,8 → 32,1; nadhled 34,4 → 33,7 / 34,1 → 33,0; kabina 34,0 → 30,8 / 34,4 → 34,5; řidič 30,9 → 31,9 / 27,4 → 27,0; **řidič v mlze 35,5 → 31,3 / 32,6 → 32,1** (viewport 1445 × 650). Nad 33,3 ms zůstává `regular` nadhled (33,7) a `stress` kabina (34,5). Rozdíly do ≈ 1 ms mezi běhy jsou šum (pojistka zasahovala jinak než minule); jde o jednotlivé běhy, ne opakovanou sérii.
