# Modely s přepínáním LOD: tablet

Navazuje na [telefonní profil geometrie a textur](3d-model-textures-phone.md). Jen návrhový experiment, nikoli integrace modelů do běžné hry.

Na tento historický experiment nyní navazuje [herní pilot pro A7](3d-painted-tablet.md): auta, otevřené vagony a listnáče s barvami ze simulace, skutečným nákladem, sezonami a statickými stínovými maskami. Níže uvedené výsledky stále popisují původní galerijní modely; měření herní integrace je oddělené.

## Co se porovnává

Profil `model_lod` používá stejný izolovaný svět, skutečně jedoucí dopravu a běžnou herní lištu jako telefonní profil. Každý ze tří pohledů (nadhled ve vzdálenosti 20, kabina lokomotivy, řidič auta) porovná současné modely, nové modely bez textur, nové modely s texturami a nové texturované modely s přepínáním LOD. Dva průchody mají opačné pořadí; celkem 24 případů po 12 sekundách, před každým dvě sekundy zahřátí v pauze. Nesmí se použít pevný krok simulace.

Pojistka a ostření při stání jsou vypnuté. Faktor rozlišení se zafixuje na základní pravidlo daného GPU: telefon BXM 1,25, tablet Adreno 610 1,0. Všechny varianty v jednom běhu mají stejný faktor. Kritérium A7 je P95 času celého snímku ≤ 40 ms, průměr a ojedinělá maxima se uvádějí zvlášť. Čas zahrnuje normální zpracování i čekání, nejde o samotný GPU čas.

## Experimentální přepínání

- Stejné tři meshe a textury jako v galerii; připraví se jednou před měřením, za jízdy se negenerují.
- Odhad velikosti podle vzdálenosti, rozměru modelu a FOV kamery v **logických pixelech**, nezávisle na rozlišení renderu. První průchod používal nad 100 px LOD 0, mezi 25 a 100 px LOD 1, pod 25 px LOD 2.
- Hystereze 15 %: nejbližší detail se drží do 85 px, návrat na nejvyšší z prostřední úrovně vyžaduje více než 115 px. Původní vzdálený detail se držel do 28,75 px. Prahy jsou pokus k posouzení, nikoli finální integrační pravidlo.
- Vyhodnocení jednou za 250 ms. Auta a vagony pouze mění sdílený mesh; stromy se rozdělují do tří MultiMesh dávek v původních regionech. Přepočítají se pouze dávky, ve kterých se některá úroveň změnila. Prázdné dávky se nevykreslují, žádný strom nemá vlastní procesní uzel.
- Souhrn zaznamenává počty objektů v úrovních 0/1/2 na konci případu a počet změn (včetně zahřátí). Cena tohoto zpracování je zahrnutá v celém snímku.

Stejná omezení jako telefon: ponechané původní kmeny, ukázková bedna vagonu navíc, barvy z galerie a přizpůsobení obálce původních vozidel. Nejde o konečné proporce, fungování nákladu, výběr a sezonní varianty. Ovládání běžné hry se nemění. Texturovaný a LOD nadhled i řidič mají po změření desetisekundovou pauzu pro skutečný adb snímek; snímání je mimo měřený interval.

Po prvním průchodu přibyla politika `logical-px-v2`: na slabém GPU (A7) je mez LOD 1/2 40 px místo 25 px, s hysterezí 34/46 px; nejbližší detail zůstává na 100 px. Na ostatních GPU zůstává mez 25 px. Objekty za kamerou drží levnou siluetu LOD 2 pro stíny. Tato změna není globální snížení rozlišení. Nový profil `model_lod_tune` měří jen současné modely a laděný LOD ve stejných dvou pořadích (12 případů), aby se zbytečně neopakovaly již změřené varianty bez přepínání. Také `model_lod` nyní používá aktuální politiku; první data níže vznikla ještě před úpravou.

## Opakování

```powershell
./tools/experiment-3d-android.ps1 -Device <serial-tabletu> -KeepInstalled -Fixture regular -Profile model_lod -TimeoutSeconds 600
# Další svět bez nového exportu/instalace:
./tools/experiment-3d-android.ps1 -Device <serial-tabletu> -KeepInstalled -Fixture stress -Profile model_lod -Apk <view3d.apk> -ReuseInstalled -TimeoutSeconds 600
# Pouze ověření aktuálního LOD proti současné hře (12 případů):
./tools/experiment-3d-android.ps1 -Device <serial-tabletu> -KeepInstalled -Fixture regular -Profile model_lod_tune -Apk <nové.apk> -TimeoutSeconds 600
```

Benchmark zůstává nainstalovaný, oznámení Family Linku se nemění. Běžná hra a skutečný uložený svět nejsou součástí měření. Výsledky, logy a PNG zůstávají v systémovém temp; přijaté souhrny patří do `work/benchmarks/`.

## Výsledky

Galaxy Tab A7 (SM-T500), Adreno 610, na nabíječce. Na začátku 84 % a 23,5 °C podle služby baterie; nejde o senzor GPU. Skutečný viewport ve všech případech 1280 × 768, MSAA vypnuté, pojistka vypnutá. Časy obou zařízení nelze přímo porovnat jako test síly hardwaru: telefon kreslil 2000 × 900 a tablet jiný počet pixelů a profil stínů.

### První průchod, regular, politika 100/25 px

24 případů, všechny doběhly a vykazují pohyb dopravy. Nadhled je bez slunečních stínů (tabletové falešné stíny), oba pohledy kabiny se slunečními stíny. Stejný stav platí pro všechny varianty daného pohledu. Uvedené P95 je rozmezí dvou opakování, průměr aritmetický průměr dvou průměrů, maximum nejdelší snímek obou běhů.

| Pohled | Varianta | P95 ms | Průměr ms | Maximum ms |
| --- | --- | ---: | ---: | ---: |
| Nadhled 20 | současná | 34,83–36,57 | 26,49 | 46,58 |
| Nadhled 20 | LOD 0 bez textur | 66,36–66,84 | 42,13 | 85,28 |
| Nadhled 20 | LOD 0 s texturami | 64,48–66,60 | 40,91 | 71,28 |
| Nadhled 20 | přepínaný LOD | 39,41–40,68 | 29,79 | 61,97 |
| Kabina vlaku | současná | 21,06–21,15 | 19,33 | 47,89 |
| Kabina vlaku | LOD 0 bez textur | 32,64–33,40 | 24,69 | 47,56 |
| Kabina vlaku | LOD 0 s texturami | 30,12–32,97 | 24,37 | 48,83 |
| Kabina vlaku | přepínaný LOD | 25,43–25,77 | 21,33 | 48,60 |
| Řidič auta | současná | 22,56–22,79 | 20,87 | 40,06 |
| Řidič auta | LOD 0 bez textur | 34,60–35,12 | 26,72 | 49,44 |
| Řidič auta | LOD 0 s texturami | 32,27–32,54 | 25,93 | 43,62 |
| Řidič auta | přepínaný LOD | 27,34–27,50 | 22,90 | 49,59 |

LOD odstranil velkou část ceny detailních modelů, ale nadhled v jednom opakování překročil 40 ms. Z toho plyne následující samostatné ladění, nikoli přijetí původního nastavení jako vyhovujícího. Snímky texturované i LOD scény byly přímo prohlédnuté; normální obraz v nadhledu i u řidiče.

### Laděný LOD

Politika `logical-px-v2`, 12 případů v regular a 12 ve stress, stejným APK. Všechny doběhly, mají správné rozlišení a skutečně jedoucí silniční i železniční dopravu. Čtyři skutečné snímky nadhledu a řidiče byly přímo prohlédnuté: normální úplný obraz, zblízka viditelná kůra i kresba korun. Ve scéně stress je na konci například rozdělení 12/87/325 objektů do LOD 0/1/2, celkem 424 = 30 aut + 15 vagonů + 379 listnáčů. Počty se vztahují ke všem spravovaným objektům, ne jen právě vykresleným. Zaznamenané změny potvrzují skutečné přepínání, ne pouze jinou statickou variantu.

| Svět | Pohled | Varianta | P95 ms | Průměr ms | Maximum ms |
| --- | --- | --- | ---: | ---: | ---: |
| regular | Nadhled 20 | současná | 35,83–37,13 | 27,38 | 48,26 |
| regular | Nadhled 20 | laděný LOD | 37,70–38,27 | 28,13 | 54,60 |
| regular | Kabina vlaku | současná | 21,03–21,14 | 19,39 | 47,42 |
| regular | Kabina vlaku | laděný LOD | 24,03–24,38 | 20,67 | 46,65 |
| regular | Řidič auta | současná | 22,99–22,99 | 21,01 | 47,92 |
| regular | Řidič auta | laděný LOD | 26,46–26,50 | 22,62 | 39,04 |
| stress | Nadhled 20 | současná | 30,44–31,54 | 27,75 | 60,99 |
| stress | Nadhled 20 | laděný LOD | 32,87–34,85 | 28,78 | 53,56 |
| stress | Kabina vlaku | současná | 31,93–37,94 | 27,31 | 63,43 |
| stress | Kabina vlaku | laděný LOD | 37,90–38,94 | 28,07 | 67,66 |
| stress | Řidič auta | současná | 30,96–31,09 | 27,00 | 50,56 |
| stress | Řidič auta | laděný LOD | 39,40–39,65 | 29,46 | 60,50 |

Ve všech dvanácti laděných LOD průchodech je P95 pod 40 ms. Nejmenší rezerva je **0,35 ms u řidiče ve stress**. To je splnění krátkého měření, ne dostatečná rezerva pro libovolné další detaily, počasí či zahřátí. P95 a maxima také nejsou záruka každého snímku. Rozdíly mezi světy nevykládat jako „stress je rychlejší“; krátké běhy mají odlišný průběh dopravy a kolísání zařízení, i reference se liší.

Po skončení 85 % baterie a 26 °C podle služby baterie. Benchmark zastaven a ponechán nainstalovaný. Nastavení displeje, běžná hra ani její uložený svět se neměnily. APK SHA-256 laděné varianty `E6B6AE03138CD0F50B9BDACBEBF78298EF5A64F278C7F0111316198B9946382C`.

Data všech 48 tabletových případů včetně původního průchodu: [souhrny a hash obou APK](benchmarks/3d-model-lod-tab-a7-2026-11-12.json). Logy a snímky v systémovém temp:

- Původní regular: `vlacky-tablet-3d-05dd4e7f4f3f4b41bf1ed43ad530bff5/`.
- Laděný regular: `vlacky-tablet-3d-8aa2cc78f9b34cdf9e389e0bd79e1407/`.
- Laděný stress: `vlacky-tablet-3d-28f06258cd954220ba7ccfcb0062f73f/`.

## Před integrací do hry

Převést experiment do malého herního pilotu, opravit proporce aut jednotným měřítkem a přizpůsobit kabiny; nahradit vestavěnou bednu skutečným nákladem, vrátit jednotlivé barvy vozidel a správné sezony stromů. Zachovat výběr vozidla, vlastní skrytou karoserii, nastupování a identitu cestujících. Cestující a ostatní druhy nových modelů zatím tento profil neměří.

Ručně prohlédnout pomalý zoom, rychlé rozhlížení a otočení dozadu (LOD se aktualizuje po 250 ms), změny stínů a přechody mezi úrovněmi. Zkontrolovat švy atlasu a vzdálené mipmapy. Zvlášť řešit rezervu řidiče ve stress a ojedinělé špičky, ověřit delší hraní a teplotu. Potom přepínaný LOD změřit také na telefonu; dosavadní telefonní data měřila pouze pevný LOD 0 a cenu atlasu. Pojistku vrátit až po srovnání při pevném rozlišení.

Jde stále pouze o benchmarkový prototyp; tento výsledek nezapíná nové modely v běžné hře a není důvodem k vydání nové verze.
