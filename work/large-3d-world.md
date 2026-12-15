# Velký uložený svět jako 3D benchmark

Kopie světa má rozměry 6 600 × 4 608, 4 958 buněk krajiny, 7 822 stromů a keřů, dva rybníky, jeden vlak a dvě auta. Je uložená místně v `%LOCALAPPDATA%\Vlacky\benchmarks\large-3d.world.json` mimo Git. Pro jakýkoli jiný kompatibilní uložený svět stačí změnit `-WorldFile`. Nástroj kopii předá pouze benchmarkovému balíčku, kontroluje SHA-256 při přenosu, ověří její použití a odstraní ji z telefonu po měření.

> Historické: profil `landscape_cost` („Hájky a pole“) byl po dokončení měření odstraněn z menu benchmarku, nahradil ho `grove_diag`. Příkaz níže je historická reprodukce.

```powershell
$world = Join-Path $env:LOCALAPPDATA 'Vlacky\benchmarks\large-3d.world.json'
.\tools\experiment-3d-android.ps1 -Device <G73 serial> -KeepInstalled -Fixture stress -WorldFile $world -Profile large_world,landscape_cost -TimeoutSeconds 420
```

## Výchozí stav na Moto G73

Profil `large_world` používá herní vykreslování s dynamickým rozlišením. Svět zachovává léto, jasný večer a volbu Šetřit baterii (strop 30 FPS). Měření běží 20 s v každém pohledu, v reálném čase s jedoucím vlakem a auty. Údaje zahrnují dobu, po kterou pojistka snižuje rozlišení.

| Pohled | Průměr (ms) | P95 (ms) | FPS v průměru | Konečný viewport 3D |
|---|---:|---:|---:|---:|
| Mapa | 33,34 | 37,81 | 30,0 | — |
| Celý svět | 53,66 | 95,11 | 18,6 | 1 680 × 756 |
| Bližší nadhled | 54,09 | 94,06 | 18,5 | 1 400 × 630 |
| Kabina | 36,04 | 74,04 | 27,7 | 1 680 × 756 |

## Rozklad krajiny

Profil `landscape_cost` fixuje 3D rozlišení na 1 680 × 756 a vypíná pojistku. Sedmisekundové varianty ve stejném nadhledu běží dvakrát v opačném pořadí. Zásah se týká jen dávek, jejichž celý rozsah leží přibližně 24 jednotek nebo dál v hloubce pohledu. Diagnostika polí bere dlaždice s brázdami a porost, ploty a živé ploty ponechává. Skrytí hájků je odčítací test, který ponechává běžnou aktualizaci LOD a simulaci.

| Varianta | Průměr (ms) | P95 obou běhů (ms) | Draw calls | Trojúhelníky |
|---|---:|---:|---:|---:|
| Původní geometrie | 48,3 | 71,7 / 94,6 | 449 | 1 168 303 |
| Vzdálené hájky skryté | 33,6 | 74,9 / 73,9 | 257 | 428 269 |
| Vzdálené brázdy a porost skryté | 44,0 | 77,7 / 79,5 | 395 | 937 025 |
| Jehličnany bez prostředního prstence kuželů | 48,0 | 82,8 / 86,3 | 449 | 1 045 663 |
| Jen horní plocha porostu | 46,5 | 77,2 / 83,6 | 449 | 1 004 103 |
| Obě zjednodušení | 45,8 | 81,3 / 83,0 | 449 | 881 463 |

Hájky jsou nejdražší ze dvou měřených skupin. Odčítací test snižuje vykreslovací volání i geometrii, takže nerozlišuje jejich jednotlivou cenu. Úspory samotné geometrie jsou mezi opakováními málo výrazné a P95 se spolehlivě nezkrátil. Kombinovaná varianta ubrala 24,6 % trojúhelníků, vzdálená pole ale přišla o část melírované kresby. V jediném bližším záběru se průměr změnil z 54,1 na 52,3 ms a P95 z 91,7 na 89,5 ms.

V širokém záběru už všech 5 758 instancí řízených LOD používá nejnižší úroveň (zahrnuje také keře). Samotná nejnižší koruna má 36 trojúhelníků. I kdyby všech 5 758 instancí byly koruny, jejich zjednodušení na 16 trojúhelníků by ušetřilo nejvýš dalších 115 tisíc trojúhelníků na jeden průchod. Počet volání by se nezměnil. Pro příští test mají větší prioritu větší dálkové dávky hájků a samostatná sonda občasných delších snímků.

## Větší dávky hájků a cena aktualizace LOD (Moto G73, stejný svět a profil `landscape_cost`)

Stejný široký nadhled, pevných 1 680 × 756, pojistka vypnutá, každá varianta dvakrát v opačném pořadí (průměr snímku / P95 obou běhů / draw calls / aktualizace CPU):

| Varianta | Průměr (ms) | P95 (ms) | Draw calls | CPU aktualizace (ms) |
|---|---:|---:|---:|---:|
| původní (dávky 16 buněk) | 47,1 | 73,6 / 87,0 | 449 | 10,3 |
| aktualizace LOD zastavena po prvním přepočtu | 47,4 | 80,7 / 69,0 | 449 | 8,3 |
| dávky hájků 32 buněk | 50,1 | 89,0 / 93,7 | 321 | 14,8 |
| dávky hájků 64 buněk | 48,6 | 85,4 / 87,7 | 273 | 14,0 |
| vzdálené hájky skryté (kontrola) | 33,9 | 67,4 / 73,4 | 257 | 12,0 |

- **Větší dávky nepomohly:** draw calls klesly z 449 na 321 a 273, ale průměr i P95 se zhoršily (celá velká dávka se kreslí, i když je v záběru jen její část, a aktualizace LOD znovu nahrává víc instancí). Počet vykreslovacích volání tedy není úzké místo.
- **Aktualizace LOD stojí asi 2 ms CPU na snímek** (10,3 → 8,3), ale průměr snímku se po jejím zastavení nezměnil: zátěž je na GPU, aktualizace LOD není příčina nízkých FPS ani rozhodující pro P95 (rozdíly P95 jsou v šumu).
- Kontrola (hájky skryté) potvrzuje, že cena je ve vykreslování hájků. Zjednodušení kuželů (−123 tis. trojúhelníků) čas nezměnilo, takže nejde o počet vrcholů, ale spíš o pokrytí pixelů s překrýváním korun. Další směr: **snížit překrývání ve vzdálených lesích** (například méně instancí uvnitř hustého lesa mimo okraje, nebo jedna ploška koruny pro vzdálený les), ne měnit dávkování.
- Varianty `chunks_32`, `chunks_64` a `freeze_lod` jsou jen měřicí volby (`Scenery.grove_chunk_cells`, výchozí 16); produkční chování se nemění.

## Diagnostika GPU a ředění vzdálených lesů (Moto G73, stejný svět, `grove_diag`)

Široký nadhled, pevných 1 680 × 756, pojistka vypnutá, každá varianta dvakrát v opačném pořadí (průměr snímku / P95 / CPU aktualizace / draw calls / trojúhelníky). Mezi dvěma běhy je znát zahřívání (druhé běhy o ≈ 3 až 6 ms horší), proto uvádím oba.

| Varianta | Průměr (ms) | P95 (ms) | CPU (ms) | Draw calls | Trojúhelníky |
|---|---|---|---:|---:|---:|
| původní | 45,2 / 49,5 | 73,5 / 89,2 | 11,1 | 449 | 1 168 303 |
| rozlišení 75 % (−44 % pixelů) | 38,5 / 42,9 | 63,0 / 82,4 | 10,3 | 449 | 1 168 303 |
| rozlišení 50 % (−75 % pixelů) | 35,8 / 35,7 | 71,2 / 71,1 | 10,4 | 449 | 1 168 303 |
| vzdálené koruny a keře **bez osvětlení** (diagnostika) | 33,4 / 33,4 | 38,8 / 52,8 | 6,7 | 449 | 1 168 303 |
| per-vertex osvětlení vzdálené zeleně | 43,0 / 48,0 | 63,6 / 86,5 | 6,9 | 449 | 1 168 303 |
| Lambert / bez příjmu stínů (vzdálená zeleň) | 47,3 / 48,4; 43,3 / 45,8 | 79,4 / 83,3; 68,6 / 80,3 | 6,9; 8,0 | 449 | 1 168 303 |
| hustota vzdálené zeleně 75 % (diagnostika, hash indexu) | 41,1 / 41,0 | 61,2 / 64,2 | 7,9 | 449 | 984 557 |
| hustota 50 % | 34,8 / 35,1 | 52,6 / 49,5 | 7,7 | 449 | 795 613 |
| skrytí hájků za 16 / 24 / 40 / 64 jednotkami | 33,7 / 33,8 / 34,2 / 36,5 | 71 až 76 | 12,7 až 13,1 | 257 / 257 / 257 / 321 | 428 269 (704 563) |

(Varianty bez osvětlení a s hustotou běžely se zastavenou aktualizací LOD, proto je nižší CPU; zastavení samotné čas snímku nemění, viz výše.)

**Co z toho plyne**
1. **Omezení je GPU, ne CPU ani culling.** CPU je 10 až 12 ms, draw calls a větší dávky čas nemění a v širokém záběru je všechno na obrazovce.
2. **Pixely a geometrie se podílejí obojím:** při klesajícím počtu pixelů čas klesá téměř lineárně (≈ 12 ms na milion pixelů) a při nule pixelů zbývá ≈ 32 ms (vrcholy, tvorba trojúhelníků, ostatní). Za ≈ 15 ms tedy mohou pixely a za zbytek geometrie a pevné náklady.
3. **Cena je ve vzdálené zeleni, hlavně v osvětlení:** vzdálené koruny bez osvětlení ušetří 13,8 ms, tedy stejně jako úplné skrytí. Lehčí osvětlení materiálu (per-vertex, Lambert, bez příjmu stínů) nepomohlo (≤ 2,5 ms, v šumu), takže nejde o jednotlivý prvek shaderu. Nasvícení vzdálené zeleně bez změny vzhledu se nepodařilo zlevnit.
4. **Ředění zeleně pomáhá úměrně počtu stromů** (75 % ≈ −6 ms, 50 % ≈ −12 ms při rovnoměrném výběru).

### Ředění vnitřních stromů vzdálených lesů (`Scenery.far_thin`, výchozí 0,7)

Strom v buňce lesa, jejíž aspoň šest z osmi sousedních buněk je les, se při vzdálenosti dávky od kamery nad 36 jednotek (± 15 % podle polohy dávky, hystereze 8 %) vynechá s pravděpodobností 70 % (rozhoduje hash buňky a stromu, nikoli náhoda za běhu). Stromy na okraji lesa a v tenkých lesích zůstávají. Zblízka je každý strom zpět. Týká se korun, kuželů, kmenů, keřů a sněhových čepic: koruny a keře ve `ModelLOD` (vynecháním ze skupin úrovně), kmeny a kužele posledními instancemi dávky (`visible_instance_count`); počet instancí a jejich pořadí se nemění. Rozmístění stromů, RNG, 2D mapa, ukládání, sezóny, `grove_chunk_cells = 16` a pravidla LOD zůstávají.

| Podíl ředění | Průměr (ms) | P95 (ms) | Trojúhelníky |
|---|---|---|---:|
| 0 % (původní) | 45,8 / 52,1 | 71,7 / 90,9 | 1 168 303 |
| 25 % | 42,6 / 47,7 | 66,3 / 84,6 | 1 060 357 |
| 40 % | 40,7 / 46,1 | 66,6 / 86,5 | 997 087 |
| **70 %** | **35,9 / 40,7** | **58,1 / 74,5** | **866 131** |

Ve širokém záběru se při 40 % nevykreslí 21 % a při 70 % 37 % kmenů i korun (kmenů 7 035 → 5 558 → 4 411, korun 4 480 → 3 530 → 2 805). Přínos roste s podílem téměř lineárně.

**Skutečné hraní** (`large_world`, dynamická pojistka zapnutá, rozlišení po zásahu pojistky v posledním sloupci; před → po):

| Zařízení a pohled | Průměr (ms) | FPS | P95 (ms) | Viewport |
|---|---|---|---|---|
| Moto G73 mapa | 33,3 → 33,3 | 30,0 | 38,3 → 38,2 | 2 000 × 900 |
| Moto G73 celý svět | **56,9 → 45,0** | 17,6 → 22,2 | 101,6 → 83,6 | 1 680 × 756 |
| Moto G73 bližší nadhled | **53,6 → 46,2** | 18,6 → 21,7 | 98,1 → 82,9 | 1 400 × 630 |
| Moto G73 kabina | 36,5 → 35,5 | 27,4 → 28,2 | 77,6 → 72,0 | 1 680 × 756 |
| A7 celý svět | **66,5 → 55,0** | 15,0 → 18,2 | 149,9 → 119,3 | 1 120 × 672 |
| A7 bližší nadhled | **44,0 → 37,9** | 22,7 → 26,4 | 92,5 → 75,5 | 896 × 538 |
| A7 kabina | 36,3 → 35,4 | 27,5 → 28,3 | 82,2 → 73,1 | 1 120 × 672 |

Přínos je **≈ 7 až 12 ms v nadhledech**, v kabině do 1 ms (tam je většina lesa blíž než 36 jednotek nebo za horizontem) a mapa se nemění; pojistka končí na stejném rozlišení jako předtím (Moto: stejný viewport v obou běhech), takže zrychlení nevzniklo jejím ubráním. Cíl 8 až 12 ms je v širokém nadhledu splněn, ale 33,3 ms (30 FPS) ani zdaleka: celý svět zůstává na 22 FPS.

**Vizuálně** (PC, `tools/grove_thin_probe.gd`, stejné kamery, tabletový režim): okraje a siluety lesů zůstávají, v širokém a středním záběru je rozdíl mezi 0 %, 40 % a 70 % sotva patrný, jen les vypadá o něco řidší uvnitř. Obrázky: [wide-mid-near.jpg](large-3d-world/wide-mid-near.jpg), [zoom-sequence.jpg](large-3d-world/zoom-sequence.jpg) (zoom z celého světa k lesu, horní řada všechny stromy, dolní 70 %), [cab.jpg](large-3d-world/cab.jpg). Počet vykreslených stromů se při zoomu mění po jednotkách až desítkách (z ≈ 20 000 instancí, žádný skok), protože každá dávka má vlastní hranici.

**Rizika a zamítnuté varianty**
- Zamítnuto: větší dávky (32 a 64 buněk, horší), nasvícení materiálu (nepomohlo), neosvětlené vzdálené koruny (13,8 ms, ale mění vzhled; i nejjednodušší lehčí osvětlení nepomohlo), skrytí hájků a zjednodušená geometrie z předchozího kola.
- Ředění je výtvarná volba: les je v dálce uvnitř řidší a zbylé stromy mohou při přiblížení „přibýt“ v pásu kolem 36 jednotek (pás je rozptýlen po dávkách, ne po jednom stromě).
- Pokud by se při hraní pop stromů zdál rušivý, stačí `Scenery.far_thin := 0.4` (≈ −5 ms) nebo 0.
