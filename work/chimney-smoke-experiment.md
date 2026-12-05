# Experiment kouře z komínků (`exp/chimney-smoke-v2`)

Vyhodnocení vizuálního a výkonového experimentu procedurálních variant kouře z komínků ve 2D a 3D pohledu hry Vláčky, navazující na WIP revizi `6cd5e6d` (`exp/chimney-smoke`).

## Přehled variant a opravy oproti `6cd5e6d`

Sdílený výběr `SmokeVariants.current` (`scripts/smoke_variants.gd`) platí současně pro 2D (`scripts/smoke.gd`) i 3D (`scripts/view3d/chimney_smoke.gd`) a přepíná se za běhu bez přestavby světa:

- **`baseline` (výchozí):** původní 2D kroužky (`draw_circle`) a původní 3D low-poly `MultiMesh` ze čtyř překrývajících se kuliček (`ChristmasModels.puff()`, `SLOTS = 48`).
- **`A`:** malé nepravidelné samostatné obláčky (`birth_2d` 10–13 px, `birth_3d` 0,15–0,20 m, růst 1,6×, vítr 12 %, nepravidelnost 45 %, ~3 živé obláčky na komín).
- **`B` (preferovaná):** měkké stylizované chuchvalce (`birth_2d` 13–17 px → ~32–42 px, `birth_3d` 0,20–0,26 m → ~0,50–0,65 m, růst 2,5×, vítr 25 %, nepravidelnost 65 %, ~4 živé obláčky na komín / typicky 3–6 živých).
- **`C`:** varianta B se silnějším větrem (65 %) a výrazným směrovým protažením podél větru (`stretch = 0.62`).

### Opravené nedostatky z předchozího WIP

1. **Procedurální atlas (`SmokeVariants._paint_cell`):** místo malých laloků skládaných přes `maxf` používá centrální jádro + 4–6 nepravidelně rozmístěných laloků sečtených přes měkké metaballové pole `(1 - d^2)^2` a okraje přes `smoothstep`, takže každá ze 6 siluet plynule pokrývá ~70–85 % buňky s čistým průhledným okrajem bez prosakování mezi buňkami. Počáteční náhodný náklon `angle` byl omezen kolem svislé osy (`±0,42 × irregular`), aby horní teplé nasvětlení a spodní teplá šedobílá zůstaly nahoře a dole.
2. **Měřítko obláčků:** parametry `birth_2d` a `birth_3d` zvětšeny na hračkové měřítko odpovídající chalupám a komínkům.
3. **3D billboard shader (`ChimneySmoke.CLOUD_SHADER`):** odstraněno převrácení `1.0 - UV.y` (`UV = (cell_xy + UV) / grid`), takže u `QuadMesh` (`UV.y = 0` nahoře) zůstává horní světlo nahoře; přidán `uniform vec3 tint` (`set_evening()` ze `WorldView._sync_environment()`) pro jemné večerní ztlumení a `aspect` přes `INSTANCE_CUSTOM.a`.
4. **PowerVR BXM-8-256 oprava v `ChristmasModels`:** při prvním měření pohledu z kabiny (`baseline_cab`, kde `sun.shadow_enabled = true`) spadl ovladač PowerVR `GLSLCompileToUniflex` na materiálech `ChristmasModels` (`solid`, `light`, `painted`, `soft_white`), kterým chybělo `ShadowCompatibility.configure_opaque(...)`. Po doplnění prošly všechny případy bez pádu.

## Měření na telefonu Moto G73 5G (`ZY22HCGNVX`)

Měření 2026-12-05, Moto G73 5G, PowerVR B-Series BXM-8-256, OpenGL ES 3.2 `1.15@6133110` (`gl_compatibility`), Android 14. Profil `gameplay_smoke` na fixture `regular` (12 domků, všech 12 obydlených a kouřících současně, zima, prosinec, vánoční mód zapnutý, `model_lod_enabled = true`, 10 silničních vozidel, 3 vlaky, pojistka rozlišení zapnutá). Každý případ 10 s měřeného intervalu po předehřátí kouře do ustáleného stavu.

- APK: `%TEMP%\vlacky-smoke-test.apk` (balíček `cz.vlacky.hra.benchmark`, `-KeepInstalled`).
- Výsledky a snímky: `%TEMP%\vlacky-tablet-3d-887205cca54a4c33971275a3bd673ba1\results.json`.
- Ověření pohybu vozidel: ve všech 12 případech auta ujela `4 546,7–4 815,6` světových jednotek a vlaky `1 549,6–1 549,8` světových jednotek.
- Cíl telefonu: **P95 ≤ 33,3 ms**.

| Případ | Průměr (ms) | P95 (ms) | P99 (ms) | Max (ms) | Snímky | Draw calls | Primitiva | Živých obláčků | Guard | Viewport 3D |
|---|---|---|---|---|---|---|---|---|---|---|
| `baseline_overview` | 18,33 | **25,00** | 29,58 | 177,42 | 546 | 259,5 | 166 582 | 31 | `[0, 0]` | 2000×900 |
| `A_overview` | 17,14 | **21,25** | 26,23 | 45,51 | 584 | 259,7 | 154 547 | 37 | `[0, 0]` | 2000×900 |
| `B_overview` | 17,49 | **21,85** | 32,70 | 48,37 | 572 | 259,7 | 154 537 | 51 | `[0, 0]` | 2000×900 |
| `C_overview` | 17,25 | **20,89** | 31,73 | 37,33 | 580 | 259,7 | 154 545 | 48 | `[0, 0]` | 2000×900 |
| `baseline_close` | 18,00 | **21,86** | 28,51 | 45,33 | 556 | 175,3 | 121 792 | 31 | `[0, 0]` | 2000×900 |
| `A_close` | 17,35 | **22,41** | 30,92 | 48,95 | 577 | 175,3 | 109 689 | 35 | `[0, 0]` | 2000×900 |
| `B_close` | 17,63 | **23,46** | 33,81 | 45,13 | 568 | 175,3 | 109 688 | 44 | `[0, 0]` | 2000×900 |
| `C_close` | 17,22 | **21,23** | 31,55 | 53,20 | 581 | 175,3 | 109 680 | 46 | `[0, 0]` | 2000×900 |
| `baseline_cab` | 24,27 | **36,09** | 75,83 | 292,72 | 412 | 245,1 | 168 306 | 33 | `[1, 1]` | 2040×918 |
| `A_cab` | 21,19 | **36,06** | 44,40 | 76,88 | 472 | 248,1 | 156 332 | 37 | `[1, 1]` | 2040×918 |
| `B_cab` | 21,10 | **34,78** | 44,02 | 65,07 | 474 | 246,4 | 155 984 | 52 | `[1, 1]` | 2040×918 |
| `C_cab` | 21,11 | **34,35** | 41,72 | 69,20 | 474 | 246,0 | 155 931 | 47 | `[1, 1]` | 2040×918 |

### Rozpad 5s oken v kabině (`cab`, zapnuté stíny, nativní rozlišení 2400×1080 → guard 2040×918)

| Případ | 0–5 s průměr / P95 (ms) | 5–10 s průměr / P95 (ms) |
|---|---|---|
| `baseline_cab` | 29,35 / 44,36 | 20,73 / 24,75 |
| `A_cab` | 24,34 / 38,88 | 18,77 / 22,98 |
| `B_cab` | 24,08 / 37,18 | 18,80 / 23,56 |
| `C_cab` | 23,92 / 37,88 | 18,91 / 23,44 |

- **Nadhled i blízký pohled** splňují limit **P95 ≤ 33,3 ms** se značnou rezervou u všech variant (`20,89–23,46 ms`).
- **Kabina (`cab`)** spouští v úvodních 0–5 s jedno snížení rozlišení pojistkou (`guard = [1, 1]`) už u samotného `baseline_cab` (vánoční výzdoba + stíny na `2400×1080`), v ustáleném okně 5–10 s jsou všechny varianty pod limitem (`22,98–23,56 ms`). Varianty **B** i **C** jsou v průměru o **~3,17 ms** rychlejší než `baseline_cab` a šetří ~12 300 primitiv.

## Měření na tabletu Galaxy Tab A7 (`R9TR30LB53J`)

Měření 2026-12-05, Galaxy Tab A7 SM-T500 (`R9TR30LB53J`), Adreno (TM) 610, OpenGL ES (`gl_compatibility`, `shadow_compatibility: false`), Android, viewport `1280×768` (nadhled / zblízka) a `1600×960` (kabina). Stejné sestavené APK (`%TEMP%\vlacky-smoke-test.apk`, `-KeepInstalled`) a stejný profil `gameplay_smoke` (`regular`, 12 obydlených kouřících domků, zima + prosinec + vánoční mód, `model_lod_enabled = true`).

- Výsledky a snímky: `%TEMP%\vlacky-tablet-3d-3f54dbee08ce44dd8e5071244ede6e0c\results.json`.
- Ověření pohybu vozidel: auta ujela `4 788,7–4 807,9` světových jednotek, vlaky `1 549,78` světových jednotek.
- Cíl tabletu: **P95 ≤ 40,0 ms**. Pojistka rozlišení nezasáhla ani jednou (`guard = [0, 0]` ve všech 12 případech).

| Případ | Průměr (ms) | P95 (ms) | P99 (ms) | Max (ms) | Snímky | Draw calls | Primitiva | Živých obláčků | Guard | Viewport 3D |
|---|---|---|---|---|---|---|---|---|---|---|
| `baseline_overview` | 26,56 | **32,62** | 41,27 | 93,50 | 377 | 241,8 | 165 751 | 32 | `[0, 0]` | 1280×768 |
| `A_overview` | 25,35 | **29,87** | 35,22 | 98,14 | 395 | 241,7 | 153 644 | 36 | `[0, 0]` | 1280×768 |
| `B_overview` | 25,50 | **31,01** | 36,55 | 64,84 | 393 | 241,7 | 153 654 | 46 | `[0, 0]` | 1280×768 |
| `C_overview` | 24,86 | **29,08** | 34,87 | 60,42 | 403 | 241,7 | 153 644 | 44 | `[0, 0]` | 1280×768 |
| `baseline_close` | 24,97 | **29,35** | 33,57 | 66,10 | 401 | 147,3 | 120 093 | 33 | `[0, 0]` | 1280×768 |
| `A_close` | 25,73 | **31,73** | 36,88 | 60,95 | 389 | 147,5 | 108 022 | 38 | `[0, 0]` | 1280×768 |
| `B_close` | 24,48 | **29,21** | 33,52 | 61,95 | 409 | 147,4 | 108 015 | 44 | `[0, 0]` | 1280×768 |
| `C_close` | 25,26 | **29,81** | 36,53 | 61,79 | 396 | 147,5 | 108 037 | 46 | `[0, 0]` | 1280×768 |
| `baseline_cab` | 26,24 | **31,90** | 35,69 | 72,01 | 382 | 208,3 | 160 293 | 32 | `[0, 0]` | 1600×960 |
| `A_cab` | 25,75 | **31,03** | 37,78 | 64,18 | 389 | 208,0 | 148 048 | 37 | `[0, 0]` | 1600×960 |
| `B_cab` | 26,00 | **31,98** | 36,58 | 64,90 | 385 | 207,7 | 148 053 | 52 | `[0, 0]` | 1600×960 |
| `C_cab` | 26,01 | **31,09** | 38,72 | 65,02 | 385 | 207,9 | 148 043 | 50 | `[0, 0]` | 1600×960 |

- **Všech 12 případů na Galaxy Tab A7 splňuje limit P95 ≤ 40 ms s rezervou 8–11 ms** (`29,08–32,62 ms`) a bez zásahu pojistky rozlišení (`guard = [0, 0]`).
- **Varianta B proti `baseline` na A7:** v nadhledu je lepší (`31,01` vs `32,62 ms` P95, `−1,06 ms` průměr), zblízka je lepší (`29,21` vs `29,35 ms` P95, `−0,50 ms` průměr) a v kabině je vyrovnaná (`31,98` vs `31,90 ms` P95, `−0,24 ms` průměr) při úspoře ~12 100 primitiv a 0 extra draw callech.

## Technické posouzení kompatibility a dopadu

1. **Draw calls a geometrie:** V každém okamžiku je aktivní buď pouze `node` (`baseline`), nebo pouze `cloud_node` (`A`/`B`/`C`), takže billboard varianta přidává **0 draw callů navíc** (stále 1 `MultiMeshInstance3D` draw call pro celý svět). Počet trojúhelníků klesá ze 4 low-poly koulí (~256 trojúhelníků na obláček) na 2 trojúhelníky na billboard quad, což v 12domkové scéně snižuje celkový počet primitiv o **~12 000** (~7–10 % celé scény).
2. **Pevný pool (`POOL = 96`):** 2D i 3D pracují s pevně předalokovaným poolem 96 slotů; během života obláčků nevznikají ani se neuvolňují uzly ani GPU buffery. Neobsazené sloty ve 3D mají nulové měřítko (`_hidden`), takže degenerované trojúhelníky nevytvářejí fragmenty. Pro 12 současně kouřících domků ve variantě B je aktivních ~44–54 slotů (~50 % kapacity).
3. **Overdraw (průhledné fragmenty):** Varianty A/B/C vyměňují nízký vertexový počet za alfa-míchané billboardy (`depth_draw_never`). V nadhledu (`overview`) a kabině (`cab`) pokrývají obláčky jen zlomky procenta obrazovky, takže fragmentová cena je nižší než úspora z geometrie (proto jsou B i C rychlejší než `baseline`). Při těsném přiblížení na Moto G73 (`B_close`, P95 `23,46` vs `21,86 ms` u `baseline`) je patrný mírný nárůst P95 (+1,6 ms), průměr snímku přesto zůstává nižší (`17,63` vs `18,00 ms`); na Galaxy Tab A7 je `B_close` mírně rychlejší i v P95 (`29,21` vs `29,35 ms`).
4. **Kompatibilita `gl_compatibility` (OpenGL ES 3.2) a `mobile` (Vulkan):**
   - `gl_compatibility`: ověřeno na PC (NVIDIA RTX 4060) i reálně na obou Android zařízeních (Moto G73 PowerVR BXM-8-256 i Galaxy Tab A7 Adreno 610) bez chyb shaderu i bez artefaktů.
   - `mobile` (Vulkan): `CLOUD_SHADER` používá pouze standardní `spatial` + `render_mode unshaded, cull_disabled, depth_draw_never`, `sampler2D : source_color`, `INV_VIEW_MATRIX` a `INSTANCE_CUSTOM` v normalizovaném rozsahu `[0, 1]`; nepoužívá žádné nestandardní GLES rozšíření ani záporné/mimo-rozsahové hodnoty v custom datech. **Fyzické sestavení a běh s `-RenderingMethod mobile` zatím nebyl změřen** (otevřený bod).

## Přepnutí výchozí varianty

Výchozí hodnota v repozitáři zůstává `"baseline"`, aby se běžná hra nezměnila před schválením vzhledu uživatelem. Přepnutí na preferovanou variantu `B` lze provést buď za běhu přes `SmokeVariants.set_current("B")`, nebo trvalou změnou řádku `static var current := "baseline"` na `"B"` v `scripts/smoke_variants.gd`.
