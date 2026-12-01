# Počasí ve 3D na telefonu — 2026-11-12

Moto G73 5G, PowerVR BXM-8-256, Compatibility/OpenGL. Zdroj hry `d47d839`; navíc pouze rozšíření měřicího profilu `environment` a oprava jeho spouštěče.

## Metoda

- Jeden běh `regular` (3 vlaky, 10 silničních vozidel) a jeden `stress` (5 vlaků, 32 silničních vozidel); každý má 16 kombinací počasí a pohledu nad stejným výchozím snímkem světa. Krajina má 744 buněk, 699 stromů a 12 domků.
- Na kombinaci 2 s zahřívání v pauze a 8 s měření v běžném provozu. `clock=realtime`, běžné zpracování SceneTree; nejde o pevný krok ani čistý čas GPU. Vozidla jsou po načtení výslovně rozjeta a skutečně ujetá vzdálenost je kontrolována.
- Skutečná herní lišta a ovladač pohledu; zvuk vypnutý. Pojistka podle času snímku je vypnutá, aby neměnila porovnávané rozlišení. Nejde tedy o výsledek hry s automatickým snížením rozlišení při přetížení.
- Nadhled bez ručního pohybu a kabina 2400 × 1080; řidič 2000 × 900. MSAA vypnuto, kompatibilní stíny telefonu zapnuté. Počasí je při začátku měření už plně rozvinuté.
- Všech 32 případů prošlo kontrolou neprázdného obrazu (29–101 barev) i pohybu dopravy. Telefon byl odemčený a nabíjený; před měřením 94 % / 30 °C, mezi scénami 96 % / 31 °C (hlášená teplota baterie). Nejde o dlouhodobý tepelný test.
- Cíl telefonu: P95 ≤ 33,3 ms. Průměr ani P95 nejsou zárukou každého snímku. Rozdíly malých jednotek ms mohou zahrnovat rozptyl jediného krátkého běhu; nižší čas po zapnutí sněhu nedokazuje zrychlení.

## Výsledky

Všechny hodnoty v ms celého snímku.

| Pohled / podmínky | Regular průměr | P95 | Maximum | Stress průměr | P95 | Maximum |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Nadhled — jasno | 19,3 | 23,4 | 42,4 | 20,6 | 23,2 | 48,0 |
| Nadhled — déšť | 20,6 | 23,9 | 39,4 | 21,8 | 23,5 | 46,3 |
| Nadhled — sníh | 19,3 | 23,4 | 36,4 | 20,8 | 23,8 | 42,9 |
| Nadhled — mlha | 30,1 | 34,0 | 53,3 | 32,0 | 37,2 | 53,7 |
| Nadhled — večer | 19,3 | 22,9 | 39,0 | 21,0 | 23,9 | 56,8 |
| Nadhled — zima, sníh a večer | 20,3 | 26,5 | 44,9 | 21,0 | 23,4 | 42,5 |
| Kabina — jasno | 21,4 | 27,4 | 50,6 | 22,0 | 25,1 | 56,2 |
| Kabina — déšť | 23,0 | 29,0 | 53,1 | 23,9 | 29,5 | 45,8 |
| Kabina — sníh | 21,3 | 26,3 | 52,7 | 22,3 | 26,2 | 51,7 |
| Kabina — mlha | 29,4 | 38,6 | 60,3 | 30,7 | 39,7 | 65,0 |
| Kabina — večer | 21,0 | 27,1 | 58,4 | 22,0 | 26,8 | 55,4 |
| Řidič — jasno | 21,0 | 26,5 | 43,3 | 21,5 | 24,3 | 48,2 |
| Řidič — déšť | 23,1 | 29,1 | 40,6 | 24,1 | 29,6 | 45,1 |
| Řidič — sníh | 21,9 | 28,3 | 42,1 | 23,3 | 29,1 | 43,5 |
| Řidič — mlha | 32,2 | 46,6 | 61,3 | 34,0 | 43,8 | 52,7 |
| Řidič — večer | 21,8 | 26,0 | 41,5 | 21,7 | 25,9 | 48,5 |

## Co z toho plyne

- Déšť, sníh i samotný večer ve všech měřených pohledech a obou scénách drží limit. Déšť přidává k průměru asi 1,2–2,5 ms; jeho nejvyšší P95 je 29,6 ms. Sníh má nejvyšší P95 29,1 ms, večer 27,1 ms.
- Mlha překračuje limit ve všech šesti případech. Proti jasnu přidává k průměru 8,0–12,4 ms a k P95 10,5–20,1 ms. Nejdražší je řidič auta: P95 46,6 / 43,8 ms (`regular` / `stress`).
- Zimní sníh večer je kombinovaný scénář v nadhledu, nikoli izolované měření ceny vloček. P95 26,5 / 23,4 ms.
- Automatická pojistka je v běžné hře zapnutá; tento běh ji neměří. Následující [samostatné ověření v mlze](3d-fog-guard.md) potvrzuje zásah a návrat rozlišení, ale také mírné překročení cíle po návratu nadhledu na plný obraz. Nelze slíbit splnění P95 ve všech úsecích.
- Změny počasí za jízdy, rozhlížení ve sněhu a čitelnost nabídky ještě vyžadují vizuální hraní. Zahřívací maxima 534–1601 ms patří k prvnímu vykreslení čerstvého světa, nikoli do tabulky běžného provozu; konkrétní zásek při zapnutí mlhy v už běžící hře tento postup neizoluje.

## Zbývající dlouhé snímky

I bez mlhy se v měřeném provozu objevily jednotlivé intervaly 36–58 ms; s mlhou až 65 ms. Nejde proto jen o problém částic. `BENCH_3D_WORST` zachovává rozpis nejhoršího intervalu pro každý případ:

- Kabina za jasna `regular`: 50,6 ms, z toho 38,7 ms mezi `frame_pre_draw` a `frame_post_draw`; synchronizace 3D 1,5 ms.
- Kabina večer `regular`: 58,4 ms, vykreslovací interval 42,8 ms, synchronizace 3D 3,0 ms.
- Nadhled večer `stress`: 56,8 ms, z toho interval aktualizace před vykreslením 42,1 ms, vykreslovací interval 5,5 ms, synchronizace 3D 5,1 ms.

Tyto intervaly zahrnují práci enginu i případné čekání ovladače a plánovače; nejsou samostatnými časy GPU ani přesným profilem všech herních skriptů. Data nevykazují jedinou společnou fázi, kterou by stačilo opravit. Žádná změna herního vykreslování ani logiky dopravy se v tomto kroku nezavádí.

## Opakování a podklady

```powershell
./tools/experiment-3d-android.ps1 -Device <adresa:port> -KeepInstalled -Fixture regular -Profile environment -TimeoutSeconds 600
./tools/experiment-3d-android.ps1 -Device <adresa:port> -KeepInstalled -Fixture stress -Profile environment -Apk <stejné.apk> -ReuseInstalled -TimeoutSeconds 600
```

Spouštěč má počasí nově nahoře; původní tlačítko leželo na telefonu pod dolním okrajem a první pokus nic nezměřil. Souhrny počasí jsou omezené na 950 bajtů a nejhorší snímek se vypisuje zvlášť, aby je Android neořízl. Celé per-frame vzorky zůstávají také v reportu aplikace.

Lokální výsledky a logy v systémovém tempu:

- `C:\Users\drad\AppData\Local\Temp\vlacky-tablet-3d-b7476044ef9d4956b3b51f6de648dfe2\` — regular, APK.
- `C:\Users\drad\AppData\Local\Temp\vlacky-tablet-3d-3c98e1c4959f419fa3a3135b2a849384\` — stress.

## Diagnostika pohybu kamery po opravě přepínačů

Druhý platný běh profilu `camera`, scéna `stress`, jasno; 11 případů po 8 s v běžném časování. Na konci telefon stále nabíjený, 98 % / 33 °C (teplota baterie). V předchozím pokusu přepsal `set_mode()` dvě diagnostická nastavení: vypnutí stínu a zmenšení obrazu. Tyto dvě staré varianty jsou neplatné a jejich hodnoty se k závěrům nepoužívají. Přepínače se nyní nastavují přes ovladač až po vstupu do 3D, s kontrolou skutečného stavu.

| Varianta | Průměr ms | P95 ms | Maximum ms | Obraz | Sluneční stín |
| --- | ---: | ---: | ---: | --- | --- |
| Stání | 22,9 | 25,7 | 48,0 | 2400 × 1080 | ano |
| Posun | 20,1 | 22,8 | 45,2 | 2000 × 900 | ano |
| Zoom | 22,7 | 29,5 | 47,1 | 2000 × 900 | ano |
| Otáčení | 20,0 | 22,2 | 45,8 | 2000 × 900 | ano |
| Kombinace | 21,7 | 25,3 | 50,9 | 2000 × 900 | ano |
| Posun, bez dřívějších úspor | 38,7 | 47,2 | 68,2 | 2000 × 900 | ano |
| Zoom, bez dřívějších úspor | 43,2 | 57,5 | 71,8 | 2000 × 900 | ano |
| Kombinace, bez dřívějších úspor | 42,7 | 53,2 | 79,9 | 2000 × 900 | ano |
| Posun bez slunečního stínu | 18,4 | 21,8 | 41,5 | 2000 × 900 | ne |
| Posun, poloviční rozměry obrazu | 19,7 | 24,6 | 44,7 | 1000 × 450 | ano |
| Posun s pozastavenou dopravou | 18,6 | 21,7 | 35,1 | 2000 × 900 | ano |

Základní hra ve všech pěti pohybech drží P95 ≤ 29,5 ms, ale jednotlivé intervaly dosahují 45–51 ms. Varianta bez dřívějších úspor vypíná zároveň odstranění zadních stěn uzavřených modelů a levnější matné osvětlení; je pouze srovnávací a není současnou hrou.

Ověřené odečítací varianty v tomto krátkém běhu nevysvětlují všechny záseky:

- Sluneční stín vypnutý skutečně (`shadows=false`): průměr posunu 20,1 → 18,4 ms, maximum stále 41,5 ms.
- Rozměry obrazu skutečně poloviční (2000 × 900 → 1000 × 450, čtvrtina pixelů): průměr 20,1 → 19,7 ms; maximum 44,7 ms. Samotný počet pixelů tedy v této scéně neodstranil dlouhé intervaly.
- Pozastavení dopravy: průměr 18,6 ms, maximum 35,1 ms; aktualizace před vykreslením klesla z průměrných 14,9 na 4,8 ms. Je to měření pauzy celé hry, nikoli izolované vypnutí jednoho skriptu dopravy.
- Nejhorší platný běžný případ `camera_combined`: 50,9 ms = 13,4 ms před začátkem sledované aktualizace, 27,2 ms aktualizace před vykreslením, 10,2 ms vykreslovací interval. Synchronizace 3D je součást aktualizace a zabrala 4,2 ms; nelze ji znovu přičíst. Čas CPU viewportu byl 4,9 ms.
- GPU dotaz vrátil ve všech případech 0; tento telefon tímto API neposkytl použitelné GPU časování. Nula nedokazuje nulovou práci GPU. Pro konkrétní opravu je potřeba podrobnější profil enginu/hlavního snímku, nikoli hádání podle samotného `worst_frame`.

Platná diagnostika: `C:\Users\drad\AppData\Local\Temp\vlacky-tablet-3d-3038997e89cb44df8d40b19b7c01f2e7\`. Benchmark po doběhnutí neběží, zůstává nainstalovaný; běžná hra a její uložený svět se neměnily.


