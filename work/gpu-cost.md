# Cena GPU — druhé kolo (Galaxy Tab A7, `regular`, nadhled `near`)

**2026-11-21**, navazuje na [render-cost.md](render-cost.md). Compatibility/OpenGL ES, Adreno 610, pevných 1280 × 768, pojistka rozlišení vypnutá, vozidla jedou, 2 s zahřátí a 8 s měření, každá varianta 2× (A…B a potom obráceně). Nástroj: profil `gpu_cost` (`-Profile gpu_cost`). Nic z níže uvedeného nebylo přijato do hry.

## Dostupnost přímého měření GPU

| Cesta | Výsledek |
|---|---|
| `RenderingServer.viewport_get_measured_render_time_gpu` na A7 | **nedostupné měření** (vždy 0) |
| Totéž na PC (RTX 4060 Laptop, Compatibility) | funguje, ale celé 3D okno stojí ≈ 0,5 ms (`regular`); skrytí stromů ≈ −0,15 ms, ostatní skupiny v šumu. Poměry se **nepřenášejí** na tile-based Adreno 610, slouží jen jako kontrola, že žádná skupina není na PC GPU nepoměrně drahá |
| `/sys/class/kgsl/kgsl-3d0/gpubusy` | čtení z `adb shell` funguje, **z aplikace ne** (oprávnění, `gpu_busy_percentage` a `gpuclk` také zamítnuty) → v benchmarku nedostupné; vyzkoušeno a odstraněno |
| Godot Visual Profiler | je součástí editoru (ladění připojeného běhu); neautomatizovatelný a pro A7 nedává GPU čas v Compatibility; nepoužit |
| RenderDoc / Android GPU Inspector | **nezkoušeno**: vyžaduje ladicí sestavu a podporované zařízení/ovladač; Adreno 610 na Samsungu AGI oficiálně nepodporuje a RenderDoc by změnil ovladač. Neověřeno, nikoli vyloučeno |

Všechny závěry o GPU níže jsou proto **nepřímé** (řízené A/B experimenty podle času snímku).

## Výsledky (průměr snímku / P95 v ms; dvě měření)

| Varianta | Pixelů | Průměr | P95 | Poznámka |
|---|---|---|---|---|
| základ | 983 040 | 29,8 (28,1 / 31,5) | 37,8 (35,7 / 39,9) | CPU update ≈ 15,5 ms |
| 75 % stran (960 × 576) | 552 960 | 24,5 | 28,0 | **−5,3 / −9,8** |
| 50 % stran (640 × 384) | 245 760 | 20,0 | 22,6 | **−9,8 / −15,2** |
| disky louky bez osvětlení (`unshaded`) | 983 040 | 27,2 | 33,1 | −2,6 / −4,7, **mění vzhled** |
| disky per-vertex + Lambert | | 29,3 | 37,2 | −0,5 / −0,6, v šumu |
| box (kmeny, záhony) per-vertex + Lambert | | 30,3 | 37,8 | beze změny |
| všechny materiály Lambert | | 29,1 | 37,3 | −0,7 / −0,5, v šumu |
| všechny materiály per-vertex | | 27,9 | 33,7 | −1,9 / −4,1, mění vzhled, max 75 ms |

Opakovatelnost je omezená: dvě měření základu se liší o 3,4 ms, takže rozdíly pod ≈ 1,5 ms nejsou věrohodné.

## Závěry

1. **Snímek v `regular` je omezen počtem vykreslených pixelů**, ne draw calls: 44 % pixelů méně zkrátí snímek o 5,3 ms (P95 o 9,8 ms), 75 % méně o 9,8 ms při stejných 258 draw calls a stejné CPU práci. Cena je tedy hlavně ve fragmentech velkých ploch (louka, země). Dynamická pojistka rozlišení proto funguje správně.
2. **Osvětlení plochých disků louky stojí ≈ 2,6 ms** (P95 4,7 ms), ale ušetřit ho lze jen jiným vzhledem: per-vertex a Lambert (zachovávají vzhled) nepomohly, nasvětlení v pixelu zřejmě není to, co stojí, ale samotná vícenásobná plocha disků (overdraw) + shader.
3. **Zamítnutý kandidát: disky bez osvětlení s předpočítanou barvou** (`_ground_lit`, plochý disk se nasvětluje stálým činitelem). Na PC jsem v tabletovém režimu (malované stíny) porovnal osm stavů (jaro, léto, podzim, zima, léto/zima za soumraku, déšť, mlha) × dva pohledy: průměrný rozdíl 0,1–2,8/255, ale v zimě, za soumraku a v mlze se tón disků liší až o 5–20 % (lineární regrese lit → bez osvětlení: sklon 0,85–1,21, posun −0,12…+0,23), takže nejde o prostý činitel; zbývá strukturovaný rozdíl i po opravě sklonu (facety trojúhelníků). Vzhled by se viditelně změnil, proto **vráceno**.
4. **Neprozkoumáno**: spojení vrstev disků do jedné (zmenšení overdraw, mění strukturu vzhledu), předpočítaná barva podkladu, horizont (v šumu už dříve), mlha (jediný scénář nad 40 ms: řidič v mlze P95 40,5 ms — omezuje GPU, nikoli CPU).

## Doporučení

- Cíl P95 ≤ 40 ms v mlze splní bez změny vzhledu už jen mírně nižší výchozí rozlišení v mlze nebo agresivnější pojistka (rozlišení je jediná prokazatelně účinná páka: −5 ms při −25 % pixelů).
- Pokud se má GPU zlevnit beze změny rozlišení, je jediný reálný směr **snížit overdraw louky** (zapracovat nízkokontrastní disky do jednoho podkladu); vyžaduje výtvarné rozhodnutí a lidské porovnání obrazu.

## Oprava pořadí rozlišení (review PR #1)

Varianty `res_75` a `res_50` se původně použily před blokem pevného faktoru (`-PictureFactor`), který je při zadání přepsal. Opraveno: násobek se aplikuje až po základní velikosti a vypnutém MSAA. Měření výše **bylo pořízeno bez `-PictureFactor`** (zaznamenané viewporty 1280 × 768, 960 × 576, 640 × 384), proto zůstává platné; chyba by se projevila jen u sestavy s pevným faktorem. Kontrola `tools/gpu_cost_check.gd` (PC, okno 1280 × 720) ověřuje velikosti i MSAA bez faktoru, s 1,0 a s 0,6: základ 1280 × 720 / 768 × 432, `res_75` 960 × 540 / 576 × 324 a `res_50` 640 × 360 / 384 × 216, vždy přesně podle `roundi(okno × faktor × násobek)`. Výsledky A/B s `-PictureFactor 1.0` na A7 jsou níže.

**A7 s `-PictureFactor 1.0` po opravě** (`-Profile gpu_cost`, `regular`, viewporty zaznamenané z běhu): základ 1280 × 768, `res_75` 960 × 576, `res_50` 640 × 384, ostatní varianty 1280 × 768. Průměr / P95 v ms: základ 29,9 / 37,8, `res_75` 24,7 / 28,0, `res_50` 20,1 / 22,7, disky bez osvětlení 27,4 / 33,6, disky per-vertex 29,4 / 38,0, box per-vertex 30,4 / 38,4, všechno Lambert 29,3 / 36,8, všechno per-vertex 27,8 / 33,8. Shoduje se s dřívějším měřením (−5,2 / −9,8 ms při 75 %, −9,8 / −15,1 ms při 50 %), dřívější GPU čísla tedy opakovat nebylo nutné.
