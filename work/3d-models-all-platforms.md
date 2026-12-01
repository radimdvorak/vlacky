# Společné 3D modely na všech platformách

Navazuje na [tabletový pilot](3d-painted-tablet.md). Vydání 0.8.0 zapínalo nové modely pouze na Adreno 610. Nyní je běžný herní pohled zapíná bez podmínky OS nebo GPU; diagnostické profily mohou stále použít původní modely jako referenci.

Rozsah je společný: auta, otevřené nákladní vagony a listnáče, tři předpočítané meshe, vlastní barvy, skutečný náklad, sezony a zimní sněhové čepice. Lokomotivy, autobusy a postavy nadále používají dosavadní modely. Stínové masky zůstávají na A7; PC a telefon používají svou dosavadní techniku stínů. Materiál atlasu na PowerVR přebírá kompatibilní neprůhledné vykreslování a Android dále nepoužívá MSAA.

Pojistka mění rozlišení vykreslení; LOD mění geometrii podle velikosti na logickém plátně. Nižší rozlišení samo neposouvá prahy 160/60 px. Pojistka tedy není zárukou výkonu při přetížení simulace, stavby nebo geometrie; společné chování je třeba měřit při skutečně jedoucí dopravě.

## Ověření

Profily `models_guard` a `models_fog` srovnávají původní a nové modely ve stejném světě s normálním automatickým rozlišením a zapnutou pojistkou. Technika stínů je v obou variantách shodná. Nejde o starší galerijní prototyp ani o pevný krok simulace.

- `models_guard`: blízký nadhled, kabina lokomotivy, řidič auta a autobus; dvě opačná pořadí po 18 s, zahřátí mimo interval. PC kontrola může počet průchodů a délku zkrátit, což musí uvést ve výsledku.
- `models_fog`: řidič v mlze, původní a nové modely, po 60 s. Zaznamenává pětisekundová okna včetně stupně pojistky a aktuálního rozlišení.
- Oba profily ověřují skutečně ujetou vzdálenost aut i vlaků a snímek obrazu. Mobilní měření používá `-Device` a `-KeepInstalled`; běžnou hru nepřepisuje.

Skutečný PC render ověřuje zapnutí v běžném pohledu se slunečními stíny a zvlášť atlas s kompatibilním materiálem PowerVR. To nenahrazuje ověření fyzického telefonu.


## Výsledky 13. 11. 2026

- Cílená sada `view`: 177 kontrol, úspěch. Ověřuje také zapnutí společných modelů a pojistky v běžném pohledu. Kontroly Android nástrojů prošly a opravené izolované APK se sestavilo.
- PC (RTX 4060 Laptop GPU), `stress`, 32 aut/autobusů a 5 vlaků, 1280 × 720, skutečné časování: osm případů po 3 s s 1s zahřátím, jeden průchod. Nové modely: P95 8,407–8,431 ms, průměr kolem 8,33 ms při stropu 120 FPS. Maxima nových modelů 8,57–21,01 ms; reference měla jednorázový první dlouhý snímek 519 ms. Je to krátká kontrola PC, nikoli dlouhodobý test slabšího zařízení. Obraz se slunečními stíny a kompatibilní materiál atlasu byly přímo prohlédnuté.
- Moto G73/PowerVR, `stress`, skutečné časování a automatické rozlišení: zaznamenáno jen 7 z plánovaných 16 případů. U nových modelů nadhled P95 31,944 ms (průměr 25,59, maximum 50,30 ms; pojistka 2000 × 900 → 1700 × 765), kabina 33,421 ms (20,77 / 78,01 ms; 2400 × 1080 → 2040 × 918), řidič 28,335 ms (22,16 / 44,23 ms; 2000 × 900 beze změny). Naměřené vzdálenosti potvrzují skutečnou jízdu. Nadhled, kabina i řidič byly ověřené snímky přímo z telefonu.
- Telefonní běh je **neúplný**: telefon opustil Wi-Fi, port přestal přijímat spojení a uživatel požádal pokračovat globálním zapnutím. Z výsledků nelze tvrdit splnění limitu ve všech pohledech ani ustálený stav mlhy; kabina v celém krátkém intervalu těsně přesáhla 33,3 ms. Původní diagnostika časových oken navíc postrádala časové údaje vzorků; ty byly opravené a následný PC běh ověřil i okna. Neúplná telefonní data se zachovávají jako dílčí pozorování, ne jako úspěšná validace.

[Souhrny, stav dokončení a hashe APK](benchmarks/3d-models-universal-2026-11-13.json). Další telefonní měření může použít opravené profily `models_guard` a `models_fog`; kvůli změně portu je potřeba aktuální adresa. Benchmark zůstává nainstalovaný a nastavení telefonu se neměnilo. Globální zapnutí modelů je součástí verze 0.8.1.
