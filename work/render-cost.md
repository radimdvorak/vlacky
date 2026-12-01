# Cena vykreslování 2D/3D — Galaxy Tab A7

**2026-11-20**, Godot 4.7.2, Compatibility/OpenGL ES, Samsung Galaxy Tab A7 (Adreno 610). Benchmarkový APK `cz.vlacky.hra.benchmark` (`-KeepInstalled`), běžná hra ani uložený svět se nedotkly. Základ je `origin/main` `df3b1d7`. Data: `%TEMP%\rc_*.json` (mimo repozitář).

> Historické: profil `render_cost_trees` (druhé kolo ceny vykreslování) byl po dokončení měření odstraněn z menu benchmarku.

## Verdikt

1. **Svět `stress` je omezen CPU, ne vykreslováním.** Hlavní aktualizace trvá ≈ 32 ms ze ≈ 39 ms snímku, vykreslovací fáze jen ≈ 5 ms. Pozastavená simulace sníží průměr snímku z ≈ 39 na ≈ 26 ms; poloviční rozlišení ani vypnuté stíny nezměnily nic. Pojistka rozlišení tam nepomůže (P95 zůstává 47–49 ms i při 896 × 538).
2. **Svět `regular` v blízkém nadhledu je omezen GPU.** Pozastavení simulace zkrátí CPU aktualizaci z 15,3 na 7,4 ms, ale celý snímek se nezkrátí (28,9 → 29,2 ms): čas už určuje GPU / zobrazení. Skrytí skupin objektů pak zkrátí snímek.
3. **Největší rozlišitelná cena v GPU části:** plošné disky louky (`_wash`, mesh `flatdisc`) a mesh boxu (kmeny a záhony `slab`). Samotný horizont, voda, tráva, stromové koruny a kužele jsou v šumu.
4. **Optimalizaci jsem nepřijal.** Kandidáti níže mají měřitelný potenciál, ale bez vizuálního srovnání ve všech ročních obdobích a bez znalosti, *proč* jsou disky drahé (viz „Co dál“), by byla úprava spekulativní.

## Metoda

- Profily `gameplay`, `camera` a `prepare` ze stávajícího benchmarku; nový profil `render_cost` (a `render_cost_trees`) v `experiments/view3d/comparison.gd`, tlačítka v `tablet_entry.gd`, `-Profile render_cost` v `tools/experiment-3d-android.ps1`.
- `render_cost`: svět `regular`, tlačítko „Změřit cenu vykreslování (A/B)“, kamera `near` (pevná poloha, vlak), **pevné rozlišení 1280 × 768** (983 040 px), pojistka rozlišení vypnutá, simulace běží (vozidla jedou: v okně ujely auta ≈ 4 700 a vlak ≈ 1 800 světových jednotek, u varianty „pozastavena“ záměrně 0). Každý případ je nový svět ze stejného snímku, 2 s zahřátí a 8 s měření.
- Pořadí A B … a potom obráceně, tedy každá varianta dvakrát na různých místech řady (zahřátí zařízení). Variantu `base` měřím dvakrát.
- Varianta vždy jen **skryje** skupinu objektů (`visible = false`); nic se neodstraňuje z úložiště ani z logiky, jde o diagnostiku umístění ceny, nikoli o optimalizaci. Rozdíly samostatných „vypnutí“ se **nesčítají**.
- Skupiny se určují podle sdíleného meshe `MultiMeshInstance3D`, což znamená: `trunk` = `slab` = box, `shrub` = `bloom` = ball, `blob` = `flatdisc` = plošný disk. U `no_trees` je proto 123 uzlů (koruny 11, kužele 11, box 22, ball 50, plošné disky 29).
- Čas CPU = `mean_main_update_ms`, vykreslovací fáze = `render_phase_ms` (není čistý GPU čas), `viewport_cpu_ms` z `RenderingServer`. **`viewport_gpu_ms` je na zařízení vždy 0 → považuji za nedostupné měření**, ne za nulovou cenu GPU.

## Baseline na A7

### `gameplay`, svět `regular` (pojistka zapnutá), čas snímku v ms

| Pohled | Průměr | P95 | Max | Draw calls | CPU update | Render fáze | Viewport 3D |
|---|---|---|---|---|---|---|---|
| mapa 2D | 16,9 | 18,5 | 30,6 | 341 | 6,7 | 8,2 | 1280 × 768 |
| parkoviště | 21,4 | 24,5 | 35,9 | 87 | 12,7 | 3,7 | 1280 × 768 |
| depo | 23,8 | 27,9 | 46,5 | 146 | 13,6 | 4,4 | 1280 × 768 |
| nadhled blízko | 27,7 | 35,1 | 46,1 | 266 | 13,4 | 6,0 | 1280 × 768 |
| kabina vlaku | 24,6 | 30,0 | 55,0 | 204 | 13,6 | 5,2 | 1600 × 960 |
| řidič auta | 22,6 | 27,3 | 43,8 | 216 | 12,7 | 5,0 | 1280 × 768 |
| řidič v mlze | 29,6 | 40,3 | 70,2 | 187 | 15,2 | 5,7 | 1280 × 768 |

Cíl A7 P95 ≤ 40 ms splňují všechny pohledy kromě mlhy (40,3 ms). Vozidla jela ve všech případech.

### `gameplay`, svět `stress` (32 aut, 5 vlaků)

| Pohled | Průměr | P95 | Max | Draw calls | CPU update | Render fáze | Viewport 3D |
|---|---|---|---|---|---|---|---|
| mapa 2D | 28,6 | 39,3 | 51,5 | 387 | 20,3 | 6,4 | 1280 × 768 |
| parkoviště | 32,2 | 45,2 | 57,1 | 91 | 26,7 | 3,6 | 1088 × 653 |
| depo | 31,6 | 45,6 | 57,3 | 152 | 25,6 | 4,1 | 896 × 538 |
| nadhled blízko | 39,2 | 47,2 | 56,8 | 294 | 32,5 | 4,8 | 896 × 538 |
| kabina vlaku | 40,1 | 48,9 | 75,3 | 232 | 33,0 | 5,1 | 1120 × 672 |
| řidič auta | 38,5 | 48,5 | 58,1 | 223 | 31,7 | 4,9 | 896 × 538 |
| řidič v mlze | 38,3 | 47,4 | 66,2 | 189 | 31,9 | 4,6 | 896 × 538 |

Ve `stress` pojistka rozlišení sníží obraz až na 896 × 538, ale P95 zůstává 45–49 ms, tedy nad cílem 40 ms: rozlišení tu není hlavní příčinou.

### `camera`, `stress` (nadhled, průměr snímku v ms)

| Pohyb | Průměr | P95 | | Diagnostika | Průměr |
|---|---|---|---|---|---|
| statická | 39,6 | 47,2 | | bez stínů | 40,5 |
| posun | 38,6 | 47,3 | | poloviční rozlišení | 38,7 |
| zoom | 40,6 | 47,6 | | **simulace pozastavena** | **26,3** |
| orbit | 38,9 | 47,3 | | | |
| kombinovaný | 40,8 | 48,8 | | | |

Při pozastavené simulaci klesne CPU aktualizace z ≈ 32 na 8,0 ms; CPU kamery a viewportu naopak stoupne (`sync_camera` 3,6 → 6,6 ms), což značí, že se část práce přesunula a snímek se zrychlil o ≈ 13 ms.

### `prepare`, `stress`

| Krok | Doba přípravy | První snímky |
|---|---|---|
| první vstup (studený) | 715 ms | 1 071 / 37,5 / 51,9 ms |
| opakovaná příprava (4×) | 311–317 ms | ≈ 24 / 11,5 / 31 ms |
| studený druhý svět | 572 ms | 23 / 12 / 32 ms |
| malá úprava (2×) | 363–369 ms | ≈ 24 / 11 / 31 ms |
| rozložená příprava (3×) | 363–391 ms | nejdelší řez 39–41 ms, nejhorší snímek 51–53 ms |

Drahé fáze studeného vstupu: `scenery_terrain` 181 ms, `scenery_meadow` 90 ms, `sync` 122 ms, `scenery_houses` 65 ms. Při opakované přípravě klesnou terén na ≈ 10 ms a louka na ≈ 8 ms (mezipaměť: 20 zásahů z 20 oproti 3 ze 20 poprvé). `infra_embankments` (≈ 39 ms), `scenery_houses` (≈ 42 ms) a `roads_stations` (≈ 25 ms) se při každé přípravě opakují. První 3D snímek po studeném vstupu trvá ≈ 1,07 s (kompilace shaderů a nahrání zdrojů).

## `render_cost` — svět `regular`, nadhled `near`, 1280 × 768

Každá varianta byla změřena dvakrát (jiné místo v pořadí). Jednotlivé hodnoty jsou ve formátu „běh 1 / běh 2“.

| Varianta | Skrytých uzlů | Průměr (ms) | P95 (ms) | Rozdíl průměru | Rozdíl P95 | Draw calls | CPU update | Render fáze |
|---|---|---|---|---|---|---|---|---|
| základ | 0 | 28,1 / 29,8 | 35,8 / 37,5 | – | – | 258 | 14,9 / 15,6 | 5,6 / 5,8 |
| bez horizontu | 1 | 28,8 / 28,0 | 35,9 / 36,0 | −0,6 | −0,7 | 257 | 14,9 / 14,7 | 5,6 |
| **bez disků louky (flatdisc)** | 29 | 25,6 / 26,1 | 30,3 / 30,2 | **−3,1** | **−6,4** | 230 | 13,7 | 5,1 |
| bez trávy a květin (blade + ball) | 92 | 29,3 / 28,8 | 37,9 / 37,0 | +0,1 | +0,8 | 232 | 15,5 | 5,5 |
| **bez „stromů“ (vše výše + koruny, kužele, box)** | 123 | 20,7 / 21,4 | 22,8 / 23,2 | **−7,9** | **−13,7** | 167 | 13,7 | 3,8 |
| bez slunečních stínů | 1 | 30,3 / 30,3 | 38,9 / 38,5 | +1,4 | +1,8 | 258 | 15,9 | 5,8 |
| bez vody | 6 | 29,0 / 28,7 | 36,6 / 36,7 | −0,1 | 0,0 | 252 | 15,2 | 5,6 |
| simulace pozastavena | 0 | 29,2 / 29,2 | 36,1 / 35,8 | +0,3 | −0,6 | 256 | **7,4** | **11,3** |

Druhé kolo (`render_cost_trees`, stejné podmínky, každá varianta 2×):

| Varianta (skrytý mesh) | Skrytých uzlů | Průměr (ms) | P95 (ms) | Draw calls |
|---|---|---|---|---|
| základ | 0 | 28,2 / 29,5 | 35,7 / 38,0 | 258 |
| bez korun (`crown`) | 11 | 28,2 / 28,8 | 36,0 / 36,6 | 247 |
| bez kuželů (`cone`) | 11 | 28,8 / 28,2 | 36,4 / 36,4 | 247 |
| **bez boxu (kmeny + záhony `slab`)** | 22 | 27,2 / 26,1 | 33,9 / 31,3 | 236 |
| bez ballů (keře + květy) | 50 | 29,9 / 29,1 | 38,5 / 36,5 | 240 |
| bez všech „stromů“ | 123 | 20,8 / 20,9 | 24,8 / 23,1 | 167 |

### Co z toho plyne

- **Opakovatelnost:** páry běhů se liší o ≤ 1,7 ms (typicky ≤ 0,8 ms). Rozdíly pod ≈ 1 ms (horizont, voda, tráva, koruny, kužele) považuji za šum. Rozdíly `no_wash` (−3,1 ms) a `no_trees` (−7,9 ms) se opakují v obou kolech a obou pořadích.
- **CPU vs. GPU:** skrytí skupin sníží `render_phase_ms` a `viewport_cpu_ms` jen o 0,5–1,8 ms, zatímco snímek se zkrátí o 3–8 ms; počet draw calls nevysvětluje rozdíl (−28 volání → −3,1 ms; −91 → −7,9 ms, ale tráva s −26 volání nezkrátila nic). Pozastavená simulace snímek nezrychlí. To ukazuje na **omezení GPU (vyplnění pixelů / vertexy), ne na CPU odesílání**. Přímé potvrzení (`viewport_gpu_ms`) chybí, protože Compatibility na A7 tuto hodnotu neposkytuje.
- **Nesčítání:** koruny, kužele, box, ball a disky dávají dohromady ≈ 3–4 ms, skupina „stromy“ 7,9 ms. Rozdíly nejsou aditivní (společné pixely se po skrytí jednoho meshe dají na jiném místě vykreslit levněji), proto je správně uvádět jen pořadí, ne součet.
- **Slunečné stíny:** na A7 je slunečný stín v tomto profilu už vypnutý (malované masky), `no_shadows` tedy testuje jen `apply_shadows(false)`; +1,4 ms je pravděpodobně přepnutí na falešné stíny. Cenu masek jsem neizoloval.
- **Rozlišení:** `render_cost` drží ve všech případech 1280 × 768; pojistka byla vypnutá, takže rozdíly nevznikly změnou počtu pixelů. V `gameplay`/`stress` pojistka rozlišení snižuje samočinně (viz tabulky), proto se ceny tam nesrovnávají.

### Jednorázové záseky vs. průběžná cena

- **Průběžná cena:** `regular` blízký nadhled ≈ 28 ms průměr / 36 ms P95 (GPU), `stress` ≈ 39 ms / 47 ms (CPU).
- **Jednorázově:** první 3D vstup ≈ 715 ms + první snímek ≈ 1,07 s; každá malá úprava ≈ 365 ms při jednom 40 ms řezu; maximum snímku v `gameplay` je 46–75 ms (`stress` kabina 75 ms). V `prepare` nejhorší snímek rozložené přípravy ≈ 52 ms.

## Tři nejlepší kandidáti na optimalizaci bez vizuálního dopadu

1. **Plošné disky louky (`flatdisc`, 29 uzlů v tomto pohledu): −3,1 ms průměr, −6,4 ms P95.** Samotné skrytí mění vzhled, proto je to jen horní mez. Kandidátem je levnější materiál/stejný výsledek, tedy zjistit, zda 12trojúhelníkové disky stojí v pixelech nebo ve fragmentovém shaderu (osvětlení, mlha, per-instance barva), a zda je jejich osvětlení nutné pro ploché nasvícení ze shora. Plán `PLAN.md` bod 4b (zapracovat barvy do podkladu) zůstává možný, ale mění strukturu vzhledu.
2. **Mesh boxu (kmeny stromů a nízké záhony `slab`, 22 uzlů): −1,5…−2,2 ms průměr, −4 ms P95.** Podezření: záhony (`slab`) jsou velké ploché boxy s plnou plochou fragmentů; stojí za rozdělení na kmeny a záhony, aby bylo jasné, co z toho je dražší, a potom zvážit plochý quad místo boxu u záhonů (stejný pohled shora, 2 trojúhelníky místo 12).
3. **Hlavní CPU aktualizace ve `stress` (≈ 32 ms z ≈ 39 ms).** Nejde o vykreslování, ale je to největší jednotlivá položka celého snímku a jediná, která drží P95 nad cílem 40 ms. Pozastavená simulace ji sníží na ≈ 8 ms. Další krok: instrumentovat `WorldView.sync()`, `read_vehicles()`, `_sync_payloads()` a bránami/animovanými stavbami (PLAN bod 4d); optimalizace nesmí změnit provoz ani determinismus.

Dále: horizont, voda a tráva jsou pod 1 ms a **nejsou** kandidáty. Lampy nebyly v tomto profilu měřeny — fixtury neobsahují žádné lampy; měří je samostatný profil `lamps`.

## Co dál

- Rozdělit `flatdisc` na disky louky a kontaktní stíny a zjistit, zda je cena v pixelech (zmenšit jejich průměr o jeden poloměr a změřit) nebo ve shaderu (stejný tvar s jednoduchým materiálem). Teprve potom navrhnout změnu a porovnat snímky stejného světa v nadhledu, kabině, zimě a večer.
- Zopakovat `render_cost` na `stress` s pojistkou vypnutou a pevným rozlišením; zatím je změřeno jen `regular`.
- Zkusit Godot Visual Profiler na PC pro rozdělení CPU/GPU (A7 neposkytuje GPU čas).
- Před jakoukoli změnou ověřit A7 P95 ≤ 40 ms v obou světech se zapnutou pojistkou.

## Soubory

- `experiments/view3d/comparison.gd` — `render_cost_cases`, `tree_kinds_only`, `_hide_render_cost_group`
- `experiments/view3d/tablet_entry.gd` — tlačítka `render_cost` a `render_cost_trees`
- `tools/experiment-3d-android.ps1` — profily `render_cost` a `render_cost_trees`
