# 3D — současný výkon na tabletu

**2026-11-10**, Samsung Galaxy Tab A7 SM-T500 / Android 12 / Adreno 610. Godot 4.7.2 release, Compatibility/OpenGL, displej 2000 × 1200, viewport 1280 × 768, MSAA vypnuté, ortogonální stíny do 45 jednotek. [Úplná data](benchmarks/tablet-2026-11-10.json), [2D a odezva](performance-report.md).

## Verdikt

Aktuální [přímé srovnání pohybu kamery](3d-camera-performance.md) po úpravě materiálů: posun 41 FPS v běžném a 36 FPS v zátěžovém světě, zoom 37 / 34 FPS. P95 posunu je 30–31 ms, zoom 35–36 ms; zbývají ojedinělé delší snímky. Následující tabulky zachycují předchozí základní sadu před touto optimalizací, včetně kabin, počasí a opravy večera.

Měření navíc odhalilo a potvrdilo opravu večera: skrytá 2D vrstva dál připravovala lampy a kontrolovala jejich zakrytí stavbami. Ve 3D se tato práce nově vynechá; na mapě zůstává. Večerní nadhled v zátěži se zlepšil **19,8 → 34,4 FPS** (50,49 → 29,03 ms/snímek), zimní večer se sněhem **19,7 → 31,3 FPS**.

## Pohledy nad společným světem

Běžný svět: tři vlaky, osm aut, dva autobusy. Zátěž: pět vlaků, třicet aut, dva autobusy. Oba mají oblast 2496 × 1728, osm kolejových tahů, čtyři výhybky, čtyři vesnice, lesy, pole, vodu, mosty a tunely. Tyto případy používají experimentální lištu a stejný řadič jako hra.

| Pohled | Běžný FPS | P95 ms | Maximum ms | Zátěž FPS | P95 ms | Maximum ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 2D | 59,8 | 17,77 | 33,16 | 38,8 | 30,88 | 40,42 |
| 3D nadhled | 35,0 | 37,47 | 57,62 | 33,9 | 33,97 | 42,25 |
| Lokomotiva | 52,9 | 21,37 | 35,47 | 37,8 | 30,81 | 51,60 |
| Auto | 43,6 | 26,67 | 37,00 | 34,5 | 38,47 | 48,03 |
| Autobus | 49,9 | 23,14 | 34,60 | 37,8 | 30,62 | 51,09 |
| 2D posun/zoom | 59,9 | 18,00 | 46,87 | 39,4 | 30,67 | 43,24 |
| 3D posun/zoom | 29,7 | 45,84 | 57,37 | 28,0 | 41,63 | 77,89 |

## Počasí a běžná herní lišta

Zátěžový svět, běžná herní lišta místo experimentálního panelu a přímo aktivní herní řadič; po opravě skrytých 2D světel. Počasí, večer a sezona se nastaví před zahříváním, každý případ začíná novým světem ze stejného snímku.

| Scéna | FPS | Průměr ms | P95 ms | Maximum ms |
| --- | ---: | ---: | ---: | ---: |
| Nadhled, jasno | 34,6 | 28,94 | 33,65 | 64,38 |
| Nadhled, déšť | 29,4 | 34,06 | 40,49 | 56,77 |
| Nadhled, sníh | 34,3 | 29,11 | 33,24 | 55,53 |
| Nadhled, mlha | 29,2 | 34,20 | 42,80 | 65,71 |
| Nadhled, večer | 34,4 | 29,03 | 33,97 | 62,24 |
| Nadhled, zimní večer a sníh | 31,3 | 31,98 | 37,82 | 54,20 |
| Kabina, jasno | 37,8 | 26,47 | 30,85 | 48,59 |
| Kabina, sníh | 37,5 | 26,67 | 30,82 | 48,01 |

Sníh přidal v těchto bězích jen ~0,2 ms/snímek. Déšť a mlha asi 5 ms celého snímku; nelze z toho určit čistou cenu GPU efektu. Do rozdílu vstupuje také délka následných kroků dopravy. Počty částic bych zatím nezvyšoval.

## Příprava, metodika a limity

- První příprava 3D geometrie běžného světa ~0,68–0,71 s, zátěže ~0,89–0,93 s. Přepnutí na již hotovou nezměněnou krajinu přibližně 6–9 ms. Po změně sezony se geometrii staví znovu. Zahřívací snímky nového světa sahaly přibližně k 1,0–1,8 s a nejsou zahrnuté do FPS již načtené scény.
- Běžné časování hry, metoda `shared-view-controller-v5`: nový svět pro každý pohled, nejméně dvě sekundy zahřívání při pauze, pak přibližně osm sekund skutečně jedoucí dopravy. Vlaky i auta se explicitně rozjedou a ujetá vzdálenost se kontroluje; každý 3D případ tuto kontrolu splnil.
- Dokončeno 14 experimentálních pohledů, osm herních scén prostředí před opravou a osm po ní; navíc 14 2D scénářů. Neúplné běhy se mezi výsledky nepočítají. Aktualizované nástroje prošly 20 offline kontrolami; opravu ověřilo 36 cílených kontrol pohledů.
- Časy zahrnují CPU, přípravu kresby, renderer a čekání. Vykreslovací fáze není čistý GPU čas. ADB sbíral logy; proběhl jeden orientační snímek paměti v zátěži (PSS ~225 MiB, RSS ~266 MiB), nikoli měření špičky či úniků.
- USB připojené, baterie 80–81 %, její teplota 22–24,5 °C; to není teplota CPU ani zkouška spotřeby. Zvuk byl vypnutý pouze v benchmarku. Balíček `cz.vlacky.hra.benchmark` zůstal nainstalovaný, běžná hra a její svět se nezměnily. Po měření je benchmark zastavený.

Dále: profilovat posun 3D kamery a jednotlivé špičky, případně rozdělit první přípravu geometrie. Dále vyzkoušet dotykové ovládání a delší hraní s dítětem; výkon je nyní ověřený, tato uživatelská zkouška jím není nahrazená.
