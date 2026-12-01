# Parkoviště, depo a cestující na Galaxy Tab A7

Měření 2026-11-13, Galaxy Tab A7 SM-T500 (Adreno 610), USB `R9TR30LB53J`, napájený a odemčený. Základ `18cb2b3`, navíc nový benchmark `gameplay` a oprava odklízení porostu z parkoviště. Telefon Moto G73 se přes `100.80.203.28:33889` úspěšně připojil, ale na žádost uživatele se před měřením přešlo na tablet; telefon měřený nebyl.

## Metoda

- Stejný snímek světa pro každý pohled. `regular`: 10 silničních vozidel, 3 vlaky; `stress`: 32 vozidel, 5 vlaků. Dvě vozidla jsou zaparkovaná, ostatní jsou explicitně rozjetá.
- Dvě parkoviště, dvě obsazená stání, dvě sedadla každého osobního auta obsazená cestujícími (16 v `regular`, 60 ve `stress`). Autobusy a původní náklady zůstávají zachované.
- Depo na přidané rovné koleji; poslední ze stávajících vlaků používá tuto kolej. Po zastavení uvnitř ho benchmark vypraví voláním `tap()`. Každý ze 14 opravených případů zaznamenal jeden odjezd z depa.
- Skutečný čas a běžné zpracování SceneTree, herní lišta, sdílené modely a automatické platformní nastavení. Pojistka rozlišení zapnutá. Žádný pevný krok 1/60 s.
- Zahřátí mimo měření, pak 18 sekund na pohled; řidič v mlze 45 sekund. Vjezd a odjezd z depa patří do měřeného intervalu. Screenshoty vznikají během následné pauzy.
- Časy celého snímku, včetně čekání na vykreslení. Nejde o čistý čas GPU ani samostatnou cenu průhledného skla. Výsledek nelze přímo odečítat od starších scén bez těchto objektů.
- Samostatný balíček `cz.vlacky.hra.benchmark`, vždy `-KeepInstalled` a explicitní `-Device`. Druhý opravený běh používá stejné APK přes `-ReuseInstalled`; skutečné kolejiště se neukládá ani nemění.

Surové souhrny, pětisekundová okna, události pojistky a nejhorší snímky: [JSON](benchmarks/3d-gameplay-tab-a7-2026-11-13.json). Obsahuje i první běh před opravou porostu. Tabulka níže je z opravené verze.

## Opravená verze: P95 / průměr / maximum v ms

| Pohled | regular | stress |
| --- | ---: | ---: |
| Mapa | 17,46 / 16,67 / 32,77 | 29,74 / 24,78 / 45,23 |
| Parkoviště zblízka | 23,81 / 20,81 / 37,20 | 30,96 / 26,53 / 47,84 |
| Depo zblízka | 26,76 / 23,04 / 39,83 | 37,91 / 28,28 / **320,04** |
| Blízký nadhled | 34,93 / 26,40 / 48,63 | 38,46 / 29,08 / 48,47 |
| Kabina lokomotivy | 30,93 / 24,69 / 53,97 | **40,31** / 29,16 / 80,76 |
| Řidič auta | 26,19 / 22,11 / 38,90 | **40,30** / 29,14 / 51,04 |
| Řidič v mlze | 39,49 / 26,72 / 67,99 | **40,43** / 29,12 / 70,42 |

Kritérium A7 je P95 ≤ 40 ms. Opravený `regular` se vešel celý, ale ve `stress` kabina, řidič a mlha mírně překročily limit. Nelze tedy označit celý krok za výkonově přijatý.

### Pojistka a rozdíly běhů

- Základní 3D obraz 1280 × 768, kabina lokomotivy ve stání 1600 × 960. Screenshot displeje má 2000 × 1200.
- Opravený `regular`: pouze mlha snížila obraz na 1088 × 653. V prvních třech pětisekundových oknech měla P95 41,75–50,65 ms; později většinou 27,40–36,23 ms, ale jedno další okno 42,35 ms. Celkových 39,49 ms nezaručuje dodržení limitu po celou dobu.
- `stress`: kabina skončila na 1360 × 816, řidič na 1088 × 653, mlha až na 896 × 538 (nejnižší stupeň). Ani celkové P95 těchto tří případů nebylo pod 40 ms.
- První `regular` před opravou měl mlhu P95 43,57 ms bez zásahu pojistky. Opravený běh 39,49 ms se zásahem. Z těchto jednotlivých běhů nelze určit, kolik rozdílu způsobila oprava porostu a kolik změna průběhu snímků či zásah pojistky.
- Ojedinělý snímek 320,04 ms v `stress/depot` nastal asi v 16. sekundě: hlavní aktualizace 22,61 ms, úsek vykreslení/čekání 295,33 ms. To neurčuje konkrétní příčinu na GPU nebo v ovladači; není potvrzeno, že ho způsobil pohyb vrat. První příprava mimo měření má také dlouhé snímky, kolem 1,1–1,4 s v opravených bězích.

## Vizuální kontrola a oprava

První skutečný snímek parkoviště odhalil lesní stromy uvnitř stání. `scripts/view3d/scenery.gd` zahrnoval mezi plochy bez vegetace domky a depo, ale ne parkoviště. Doplněna otočená plocha `ParkingLot.BOUNDS`; oblastní klíče ji zahrnou při opětovné stavbě. Opravené APK je znovu změřené v obou světech.

Snímky parkoviště po opravě, depa a řidiče (včetně mlhy) jsou normálně vykreslené. Stání jsou volná od kmenů lesních stromů; koruny sousedních stromů mohou přes okraj přesahovat. Ověřené soubory zůstávají v systémovém temp:

- Opravený `regular`: `C:\Users\drad\AppData\Local\Temp\vlacky-tablet-3d-ae1a87f190844a279a76277a50e560b6\`.
- Opravený `stress`: `C:\Users\drad\AppData\Local\Temp\vlacky-tablet-3d-f1674d746d1948ef96f8ed86f4276ccd\`.
- Před opravou: `C:\Users\drad\AppData\Local\Temp\vlacky-tablet-3d-dae3fe166cb5481596bb4b29b407cc80\`.
- APK: `C:\Users\drad\AppData\Local\Temp\vlacky-gameplay-corrected.apk`; SHA-256 v JSON.

Regrese v existujícím `experiments/view3d/smoke_test.gd` ověřuje platný snímek s novými objekty a odklizení porostu po přidání parkoviště do již postaveného 3D světa. Skutečný render: 137 kontrol, 0 selhání, návratový kód 0. První běh v sandboxu měl stejný počet úspěšných kontrol, ale selhal při čtení systémových certifikátů; opakování mimo sandbox vyřešilo návratový kód. PowerShell parser a `git diff --check` bez chyb.

## Opakování záseku u depa (2026-11-13)

Profil `gameplay_hitch`, stejný napájený A7, `stress`, skutečně jedoucí doprava, čtyři případy po 30 s, stejné rozlišení 1280 × 768 a vypnutá pojistka. Dvě opakování základu obklopují diagnostiku neprůhledného skla a zastaveného přepínání LOD. Jsou to diagnostické varianty mimo běžnou hru.

| Varianta | P95 / průměr / maximum ms |
| --- | ---: |
| Základ 1 | 31,61 / 27,17 / 61,33 |
| Neprůhledné sklo | 36,46 / 27,76 / 51,95 |
| Zastavené přepínání LOD | 34,10 / 27,18 / 48,57 |
| Základ 2 | 35,82 / 27,60 / 51,24 |

Žádný měřený snímek nepřesáhl 80 ms; původních 320 ms se nezopakovalo. Příčinu nelze spolehlivě připsat sklu, změně LOD ani vratům. Pořadí jednotlivých P95 bez opakovaného A/B neopravňuje k závěrům o ceně skla obecně; jde o konkrétní pohled na depo, nikoli kabinu u jiných aut. Zahřívací snímky mimo interval zůstaly dlouhé (1,3–1,6 s). [Data](benchmarks/3d-depot-hitch-tab-a7-2026-11-13.json).

Diagnostika navíc ukládá změny LOD, počet primitiv, skrytých vozů depa a čas poslední stavby. Snímky nad 80 ms vypíše samostatně jako `BENCH_HITCH`. Sklo, LOD ani řízení depa se v běžné hře tímto pokusem nemění.

## Co ještě ověřit

- Dokončit měření nových objektů na telefonu, delší hraní a teplotu na obou zařízeních.
- Najít příčinu ojedinělého dlouhého snímku a ověřit delší kabiny a mlhu v zátěži. Pojistka snižuje rozlišení, nikoli práci simulace či složitost geometrie.
- Pokud je potřeba optimalizovat sklo nebo cestující, porovnat je samostatně ve stejném světě a při stejném rozlišení; toto měření jejich cenu neodděluje.
- Zde se měřilo léto ve dne, jasno a mlha; nejde o ověření všech sezon, večera, dotykové manipulace, ukládání ani úplný test viditelnosti cestujících přes skla ze všech úhlů.
