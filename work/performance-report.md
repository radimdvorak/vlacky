# Výkon — současný stav na tabletu

Měření **2026-11-10**, větev `experiment/3d-pc`, herní kód z `653a386`. Samsung Galaxy Tab A7 SM-T500 / Adreno 610 / Android 12, Godot 4.7.2 release, Compatibility/OpenGL. [Data včetně profilů a 3D](benchmarks/tablet-2026-11-10.json), [3D závěry](3d-tablet-experiment.md).

## Výsledek 2D

Sdružená kresba pomohla: běžný větší svět nyní dosahuje limitu kolem 60 FPS. Zátěžový svět s pěti vlaky a 32 silničními vozidly má přibližně 39–40 FPS. Dřívější orientační hodnoty před sdružením byly 37 a 23 FPS pro celý svět; nejde o souběžný A/B test stejné binárky.

| Pohled | Průměr ms | FPS | P95 ms | Maximum ms | Volání |
| --- | ---: | ---: | ---: | ---: | ---: |
| Běžný svět, celý | 16,63 | 60,1 | 17,58 | 23,64 | 237 |
| Běžný svět, vesnice 100 % | 16,64 | 60,1 | 17,82 | 21,13 | 151 |
| Zátěžový svět, celý | 25,57 | 39,1 | 32,01 | 42,00 | 251 |
| Zátěžový svět, vesnice 100 % | 24,71 | 40,5 | 28,87 | 31,18 | 155 |
| Jízda a posun, hustá scéna | 16,66 | 60,0 | 18,11 | 19,37 | 148 |
| Jízda a ukládání, hustá scéna | 16,57 | 60,4 | 17,35 | 21,95 | 173 |

Hodnoty kolem 60 FPS jsou omezené vykreslováním zařízení; výpočet 1000/průměr může vyjít mírně nad 60. Pozorování neznamená, že by byl změřený maximální výkon bez čekání.

## Odezva a jednorázové špičky

- Průjezd čtyř výhybek: P95 17,58 ms, maximum 18,56 ms.
- Náhled silnice: průměr 29,04 ms, maximum 37,12 ms; potoka 19,92 / 20,07 ms. Jde o čas aktualizace náhledu, ne celý vykreslený snímek.
- Ukládání ve vlastním souboru benchmarku: dvě zachycené operace 5,61 a 6,82 ms; nejhorší snímek scénáře 21,95 ms.
- Obnova samostatné husté scény: CPU 380 ms, první snímek 830 ms, viditelná vegetace hotová za 2,97 s. Tato příprava zůstává drahá a nepatří do FPS již načtené hry.
- Rychlá navigace (80 světových bodů/snímek, zoom 40/100/25 %): průměr 17,34 ms, P95 20,98 ms, maximum 83,84 ms; na konci nezůstaly nedokončené viditelné části.

## Metoda a omezení

Čtrnáct úplných 2D scénářů, obvykle 180 měřených snímků po zahřátí a dokončení přípravy viditelné krajiny. Větší světy mají oblast 2496 × 1728; běžný tři vlaky a deset silničních vozidel, zátěžový pět a 32. Doprava v těchto scénách používá běžné automatické časování. Samostatný profil průjezdu výhybek používá řízené kroky a jeho FPS se nepovažují za rychlost běžného hraní.

Čas snímku zahrnuje CPU, přípravu kresby, renderer i čekání. „Vykreslovací fáze“ není čistý GPU čas. Jde o krátké jednotlivé běhy, nikoli dlouhodobou zkoušku teploty a baterie. Benchmark je tichý, zůstal nainstalovaný a běžnou hru ani její uložené kolejiště nemění.

Zbývá dlouhé stavění a hraní s dítětem, první načtení velkého světa a plynulost posunu 3D kamery; další postup je v [plánu](../PLAN.md).
