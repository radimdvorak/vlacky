# Lokální skály

Implementace 2026-11-13. Nabídka **Krajina → Skály**, tři skupiny po třech balvanech, postupné střídání při pokládání. Přenášení, koš a otáčení o 45° nebo plynule používají stejnou cestu jako domky. Na úzkém displeji se nabídka Krajina zalomí do dvou řad.

## Stav a kresba

- `scripts/rock_cluster.gd` je statická dekorace bez vlastního zpracování každého snímku. Překryté balvany se jednotlivě skryjí při stavění silnice, kolejí, vody či budovy. Mapa i 3D používají stejný odvozený seznam. Kameny neblokují dopravu a nezasahují do trasování; po odstranění překážky se opět objeví.
- `scripts/rock_art.gd` sdílí vrcholy a barvy mezi 2D kresbou, ikonou a 3D. Jaro, léto a podzim mají stejný kámen, zimní horní plochy bílou sněhovou čepici. Skály nepřidávají rostliny.
- Tři sdílené neprůhledné sítě mají 24 / 18 / 12 trojúhelníků na balvan. 3D je seskupuje podle oblastí do MultiMesh dávek a používá existující přepínání LOD po 250 ms s hysterezí, nezávisle na fyzickém rozlišení obrazu. Záložní profil bez modelového LOD používá prostřední síť.
- 2D kresba sloučí stíny i plochy do jednoho příkazu na skupinu přes existující `DrawBatch`. Původní kresba po jednotlivých ploškách zbytečně zvýšila počet vykreslovacích volání. PNG letní mapy před a po sloučení mají stejný SHA-256 `a9c32e2c590f81c6aad266719d5ebd13b4336925bf06268671e64b92b073a3ed`, vzhled tedy zůstal přesně zachovaný.
- Formát uložení 26 přidává variantu skupiny; starší světy se převedou bez změny obsahu. Historie zachová konkrétní uzel, polohu, natočení i variantu.

## Ověření

- Úplný regresní profil: 2 237 kontrol, 0 selhávajících sad. Nový scénář v `tests/advanced_play_test.gd` pokrývá nabídku, tři varianty, otáčení, přesun, koš, historii, ukládání a ustupování nové silnici, koleji a budově. Následné cílené ověření má 22 kontrol bez selhání, včetně dvou doplněných kontrol vody.
- 3D smoke: 143 kontrol, 0 selhání, včetně sdílených barevných LOD, úbytku geometrie, úplných hranic pro ořezávání, zimních barev a neměnnosti simulace při stavbě 3D.
- Skutečné rendery všech čtyř období ve 2D i v běžném 3D profilu: `C:\Users\drad\AppData\Local\Temp\vlacky-rocks-renders\`; přehled `C:\Users\drad\AppData\Local\Temp\vlacky-rocks-seasons.png`. Zimní čepice jsou ověřené v obou pohledech.

## Měření

Profil `gameplay_rocks` porovnává stejný svět s odvozenými skálami a bez nich, s běžně jedoucí dopravou, při stejném rozlišení a vypnuté pojistce. Mapa, nadhled a kabina lokomotivy trvají po 18 s; screenshot je mimo měření. V testovací krajině se z dvanácti pokusů vejde 9 skupin s 25 viditelnými balvany. Skály také odklízejí okolní vegetaci, rozdíl proto zahrnuje obě tyto změny.

Galaxy Tab A7 SM-T500 / Adreno 610, napájený, USB `R9TR30LB53J`, skutečný čas SceneTree. `regular`: 10 silničních vozidel a 3 vlaky; `stress`: 32 vozidel a 5 vlaků. V obou jsou dvě auta zaparkovaná, zbývající provoz je explicitně rozjetý a vzdálenost ověřená. Obraz 1280 × 768, v kabině 1600 × 960 pro oba členy páru; pojistka je vypnutá, aby rozdíl nerozlišením neskryla.

### P95 / průměr / maximum v ms

| Scéna a pohled | Bez skal | Se skálami |
| --- | ---: | ---: |
| regular / mapa | 17,45 / 16,68 / 47,21 | 17,52 / 16,66 / 32,37 |
| regular / nadhled | 34,42 / 26,16 / 42,78 | 36,25 / 26,79 / 45,93 |
| regular / kabina | 30,67 / 24,65 / 54,82 | 31,58 / 25,00 / 54,44 |
| stress / mapa | 29,63 / 24,72 / 46,06 | 29,62 / 24,97 / 45,95 |
| stress / nadhled | 38,90 / 29,62 / 50,29 | 39,13 / 29,54 / 48,91 |
| stress / kabina | **40,04** / 29,26 / 82,40 | **40,19** / 29,51 / 81,59 |

Po sloučení přidává 2D kresba devět skupin pouze 9 vykreslovacích volání (regular 248,65 → 257,63; stress 303,54 → 312,58). Původní kresba po ploškách měla v regular 673,75 volání a P95 19,20 ms; sloučená verze 257,63 a 17,52 ms.

Nadhled i mapa se vejdou do P95 40 ms. Nativní kabina ve stress je mírně nad limitem v obou variantách; celý krok proto není zárukou dodržení limitu na A7. Cena skal v průměru tohoto nadhledu je regular +0,64 ms a stress −0,08 ms; druhý rozdíl je v běžné variabilitě. Delší ověření kabiny s pojistkou zůstává v plánu. [Data včetně původní nesloučené kresby](benchmarks/rocks-tab-a7-2026-11-13.json).

Benchmark APK vzniklo před následným zpřesněním AABB skal, zkrácením testu zásahu na skálu mimo její obrys a úpravou ikony naposledy vybraného nástroje Krajina. Geometrie, barvy a počet kamenů jsou stejné; zpřesněné hranice jsou pokryté posledním 3D smoke testem. SHA-256 APK a tato odchylka jsou zaznamenané v JSON. Po poslední změně ikony proběhl skutečný render nabídky.

Zbývá telefon, delší hraní na obou zařízeních a zkouška ovládání s dítětem. Jednotlivý krátký pár běhů neprokazuje cenu menší než běžná variabilita snímků.
