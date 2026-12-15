# Character Art VI-Integration I — společná animace človíčků a zvířátek

Stav k 2026-12-12: větev `experiment/character-art-vi-integration`, změřená na PC, Galaxy Tab A7
a Moto G73. G73 limit splnil, A7 ne (nesplní ho ani se statickými postavami).
Závěrečná integrace před 0.36.0 (části A–D níže): animace jsou ve hře výchozí zapnuté
(`auto`, limit A7 16 / ostatní 32, commit `989c98f`) a `CHANGELOG.md` má položku v `[Nevydáno]`.
Integrační větev obsahuje Maintenance VII (`b1a6e31`) a `main` po `b5e7fee` (nižší mosty).
Stav před vydáním shrnuje část E. Uživatel potvrdil obraz na A7 a schválil sloučení do `main` (12. 12. 2026). Verze a tagy se neměnily.
Výsledky na `b2c9f29` uživatel 12. 12. 2026 předběžně schválil; rozlišení A7 (část C) zavedeno potom.

## Revize a vstupy

- Základ `experiment/character-art-vi-animation` @ `0ee8fc9` (VI-A5 limit, opravená sonda `1bbad48`).
- Merge `e7ab25d`: VI-B @ `03f9896` (textově čisté).
- Merge `18ff978`: VI-C @ `8a05009`. Tento merge commit obsahuje vedle vyřešení konfliktu i
  integrační změny (limit, cache, ledger), protože se překrývaly na stejných místech.
- Poslední změna produkčního kódu `3288ace`. Pozdější commity mění jen sondu, wrapper
  (poslední `8ec1382`), dokumentaci a výsledky.
- `origin/main` (`da2e435`) je předkem všech vstupů, z `main` nebylo co přebírat.

## Vyřešené konflikty

Textové: šest míst v `scripts/view3d/world_view.gd`.

Sémantické:

- Pilotní brána `rigid_pilot_ok` odstraněna z kódu i testů (pevné části mají všech 18 vzhledů).
- Staré `PersonWalk.MAX_ANIMATED` převedeno na efektivní limit nebo `MAX_ANIMATED_LIMIT`.
- Zvířata ignorovala limit 0 a jejich šablony při něm dál pekly UV2.
- Dvě odvozené cache (64 + 16) sloučeny do jedné; odpojení posledního držitele už položku
  nemaže, takže se tentýž mesh nedělí znovu.
- Přepnutí techniky: z VI-C přestavba jen dotčené skupiny, z VI-A5 zachování LOD, nyní pro obě.

## Architektonická rozhodnutí

- Jeden limit 0/8/16/32 (`RenderOptions.person_walk_max_animated`, název kvůli kompatibilitě,
  platí i pro zvířátka) a jeden výběr nejbližších s hysterezí. Do limitu se počítá shader,
  pevné části i dobíhající instance. Žádné kvóty ani regulace podle FPS.
- Jedna odvozená cache pevných částí s kapacitou 64 a značkou skupiny.
- Fyzické shaderové instance sleduje omezená diagnostická evidence;
  platí fyzické ≤ držitelé ≤ limit.
- Hra má jediný `WorldView`, rozpočet se mezi pohledy nesčítá. Neaktivní 3D pohled drží
  nejvýš limit instancí.
- PowerVR (VLACKY-5): obě továrny materiálu vracejí `null` bez vytvoření shaderu,
  obě skupiny přejdou na pevné části, jinak statiku. Ověřeno jen bránou na PC.
- Vzhled, shadery, rig, profil `cubic`, krok 0,35 m, LOD2 a stíny se neměnily. Simulace,
  ukládání a 2D beze změny; z VI-C přichází jen čtení `walk_bob` a `walk_distance` do DTO.

## Testy

- `Full` na `2d2445c`: 14 sad, **10 945 kontrol, 0 selhání**, 92 s
  (`%TEMP%\vlacky-tests-8157d0bae3f7418094bed638a584fbad\results.json`). Sada `view` 5715.
- Import prošel. Integrační kontroly jsou v `tests/character_lod_checks.gd`; regresní kontroly
  oprav z review pracovník ověřil reverzně (bez opravy padají).
- Dlouhý churn na skutečném rendereru bez chyb alokace instance uniformů; saturace 32/32.

## Review

Nezávislé review Codex Sol 6.2 High (jen čtení, statické; vedoucí byl Claude Sonnet 5.5,
implementátor Muse Ember).

| Kolo | Rozsah | Nálezy | Výsledek |
|---|---|---|---|
| 1 | `da2e435..88eaf64` | 2 × P2, 2 × P3 | opraveno: návrat z mapy nad limit, člověk nad sedadlem po doběhu, materiál v horké cestě; kvadratický `_apply_subject` je už v `main`, ponechán |
| 2 | opravy | 1 × P2, 2 × P3 | oprava P3 zavedla zamrzlý doběh shaderu; opraveno v `3288ace` |
| 3 | `3288ace` | 1 × P3 | přijato jako známé (níže) |

Nálezy vedoucího mimo review: neomezený růst evidence instancí (P2, `05f1ae5`), sonda měřila
zčásti bez davu v záběru a cyklus limitů proběhl za milisekundy (opraveno `8a8976f`),
měřicí skript nebyl v commitu (doplněn), sonda na PowerVR hlásila blokaci i tam, kde běží
pevné části, a wrapper by prošel běh bez animace (`2d2445c`).

Práce Muse Ember 1.1 Max: první merge 08:26, poslední commit 11:14; opravná kola po zadání
tři (review, regrese z review, sonda a doložení měření).

## Výkon na PC

i7-13700H, RTX 4060 Laptop, Godot 4.7.2 Compatibility. Sonda
`experiments/view3d/walk_benchmark.gd`, 24 človíčků a 12 zvířátek, jedoucí doprava, 6s segmenty
A/B/B/A, vše v záběru, 32 animovaných, 2D mapa a lišta se nekreslí. Rozmezí jsou dva segmenty.
Data: [benchmarks/character-art-vi-integration-pc-2026-12-12.json](benchmarks/character-art-vi-integration-pc-2026-12-12.json).

| Režim | P50 | P95 | P99 | `view.sync` | main_update | draw calls | trojúhelníky | video / static MB |
|---|---|---|---|---|---|---|---|---|
| statika | 5,06–5,26 | 5,64–6,00 | 6,20–7,92 | 1,49–1,59 | 3,70–3,88 | 607–614 | 812–817 tis. | 125 / 94 |
| shader | 5,44–5,48 | 6,12–6,17 | 6,37–6,42 | 2,21–2,25 | 3,99–4,03 | 608–615 | 810–817 tis. | 125,5 / 95 |
| pevné části | 6,12–6,47 | 6,78–7,34 | 7,16–7,70 | 2,80–2,87 | 4,54–4,78 | 1058–1064 | 810–817 tis. | 126,5 / 95 |

Časy v ms. Shader: 32 slotů = 32 fyzických instancí. Pevné části: 0 shaderových instancí,
28 položek cache (576 KB).

- **Draw calls:** pevné části +10 na človíčka, bez stínů nohou +1,8. Jsou to dvě nohy navíc
  v barevném průchodu a ve čtyřech stínových kaskádách (2 × 5). Neoptimalizováno.
- **Churn** 40 cyklů vzhledů, sezón a LOD: cache nejvýš 45 položek / 2,1 MB, po uvolnění
  evidence instancí 0.
- **Výměna slotu:** proti ustálenému `view.sync` (~1,8 ms) neměřitelná.
- **Studené dělení meshe:** LOD0 človíček 2,8 ms, zvíře 4,0 ms; LOD1 pod 1 ms.
- **První zapnutí techniky** pro nový vzhled: celý `view.sync` 37–60 ms u človíčka,
  8–14 ms u zvířete (nové tvary s UV2, přestavba modelu, dělení).

## Otevřená rizika

- P95 53–58 ms na A7 v částech výše jsou sondy před Maintenance VII, ne aktuální doporučená
  konfigurace; závěrečné hodnocení je v části E.
- Úplně první zapnutí shaderu na A7 (prázdná cache) zastaví obraz na ~8,5 s.
- Na G73 je ve skutečné hře ověřeno, že se všech pět zvířat v pevných částech kreslí a jde;
  pohyb nohou a dosednutí při zastavení ověřeny nejsou (část D).
- Pevné části: téměř dvojnásobek draw calls v měřené scéně (G73 to zvládá) a jednorázové
  zaškubnutí, když se najednou dělí mnoho meshů (na G73 přepnutí celé scény kolem 0,8 s).
- Změna limitu 0 ↔ nenula a změna techniky přestaví modely v jednom snímku. Hra pro to nemá
  ovládání; `_apply_subject` na každý nový model (už v `main`) tu cenu zvyšuje.
- Materiál zvířete se hledá jednou za druh a průchod se složením řetězcového klíče
  (nejvýš šest malých alokací za snímek, P3).
- Známý rozdíl odstínu ručního shaderu proti standardnímu materiálu (VI-B) trvá.

## Ukázka

`%TEMP%\vlacky-character-art-vi-integration\06-joint-animation.mp4` (18 s, shader, natočeno na
produkčním kódu `3288ace`), snímky `03-joint-scene.png` a `04-joint-scene-closeup.png` tamtéž.
Scéna je z benchmarku: figury chodí rovně, i přes potok.

## Mobilní ověření (2026-12-12)

Sonda, 24 človíčků a 12 zvířátek, všech 36 v záběru, limit 32, 25s segmenty A/B/B/A.
Časy celého snímku v ms, dvě hodnoty jsou dva segmenty.
Data: [benchmarks/character-art-vi-integration-mobile-2026-12-12.json](benchmarks/character-art-vi-integration-mobile-2026-12-12.json).

| Zařízení, běh | Režim | P50 | P95 | Kritérium P95 |
|---|---|---|---|---|
| A7, 3 běhy | statika | 46,7–47,1 | 56,2–58,4 | ≤ 40: nesplněno |
| A7, 3 běhy | shader | 48,7–49,1 | 53,4–54,5 | ≤ 40: nesplněno |
| G73, 2 běhy | statika | 16,6–16,9 | 20,3–24,3 | ≤ 33,3: splněno |
| G73, 2 běhy | pevné části | 19,3–19,4 | 21,2–21,6 | ≤ 33,3: splněno |

- **Cena animace (P50):** A7 ~+2 ms, G73 ~+2,6 ms; `view.sync` A7 9,1 → 13,5 ms, G73 3,6 → 6,2 ms.
  P95 statiky je v bězích rozkolísanější než P95 animace, rozdíl P95 proto nevypovídá o zrychlení.
- **Limity 32/16/8/0/32:** ve všech bězích fyzické ≤ držitelé ≤ limit, po 0 žádné instance,
  0 chyb alokace uniformů.
- **G73 požadavek na shader:** `effective_mode=rigid`, žádné walk materiály ani shaderové
  instance, bez chyby a pádu. Ochrana VLACKY-5 funguje na skutečném PowerVR.
- **Zvířecí shader na A7:** na snímku zblízka má pes všechny díly, vzhled posoudí uživatel
  (jeden statický snímek, pohyb tím ověřen není).

Spuštění (benchmark zůstává nainstalovaný, jen SDK `adb`):

```powershell
.\tools\character-walk-android.ps1 -Device <A7 serial> -KeepInstalled -WalkMode joint -WalkLimit 32 -TimeoutSeconds 900
.\tools\character-walk-android.ps1 -Device <G73 serial> -KeepInstalled -WalkMode jointr -WalkLimit 32 -TimeoutSeconds 900
.\tools\character-walk-android.ps1 -Device <G73 serial> -KeepInstalled -WalkMode joint -WalkLimit 32 -TimeoutSeconds 900
```

Výchozí zapnutí animace a limit podle zařízení tehdy zůstávaly k rozhodnutí; zavádí je
část A závěrečné integrace níže (`989c98f`).

## Škálování a limity na A7 (2026-12-12, na displeji)

Jeden běh, jeden APK, 25 s na segment po 5 s zahřátí, stejná kamera a obnovený počáteční stav
dopravy (13 vozidel). Sonda nově kreslí 3D na displej stejnou cestou jako hra, 2D mapa a lišta
se nekreslí (ověřeno snímkem displeje). Revize sondy `441bc2b`, produkční kód `3288ace`.
Data: [benchmarks/character-art-vi-integration-scaling-2026-12-12.json](benchmarks/character-art-vi-integration-scaling-2026-12-12.json).

| Postavy (lidé+zvířata) | Animováno | P50 | P95 | P99 | `view.sync` | main_update | > 40 ms | draws | prims (tis.) |
|---|---|---|---|---|---|---|---|---|---|
| 8 (5+3) | 0 | 38,3 | 56,8 | 62,1 | 8,6 | 31,8 | 27 % | 426 | 495 |
| 8 | 8 | 38,0 | 57,0 | 62,1 | 10,2 | 31,9 | 28 % | 419 | 484 |
| 16 (11+5) | 0 | 40,1 | 56,8 | 59,2 | 9,7 | 33,3 | 44 % | 450 | 544 |
| 16 | 16 | 40,6 | 54,9 | 58,8 | 11,1 | 33,9 | 51 % | 450 | 533 |
| 24 (16+8) | 0 | 43,2 | 55,3 | 59,2 | 9,2 | 36,2 | 61 % | 486 | 634 |
| 24 | 24 | 44,6 | 56,7 | 59,0 | 12,4 | 37,0 | 65 % | 495 | 622 |
| 36 (24+12) | 0 | 47,1 | 56,3 | 65,1 | 9,4 | 39,9 | 71 % | 540 | 754 |
| 36 | 8 | 48,2 | 55,4 | 57,5 | 12,0 | 40,4 | 74 % | 538 | 739 |
| 36 | 16 | 48,8 | 56,6 | 60,2 | 12,6 | 40,8 | 74 % | 534 | 752 |
| 36 | 32 | 49,6 | 58,1 | 62,0 | 13,7 | 41,5 | 75 % | 536 | 739 |

Časy v ms. Video paměť 125,8–127,2 MB (animace ~+0,5 MB); statickou paměť release build nehlásí.

- **Počet postav stojí víc než animace:** statika 8 → 36 postav +8,8 ms P50 (~0,3 ms na postavu),
  animace 32 z 36 postav +2,5 ms.
- **Cena animace (P50):** 8 postav ~0, 16 +0,5, 24 +1,4, 36 (32 animovaných) +2,5 ms.
- **Limit ve scéně 36:** 8 +1,1, 16 +1,7, 32 +2,5 ms. Rozdíl 16 proti 32 je 0,8 ms.
- **P95** (55–58 ms) s počtem postav ani s animací zřetelně neroste, rozdíly jsou v šumu.
- **Omezení:** jeden běh bez ABBA; ujetá vzdálenost vozidel se mezi segmenty liší (283–347 m),
  takže rozdíly kolem 1 ms jsou nejisté. Ve scéně 36 lidé částečně zakrývají některá zvířátka.
- **První zapnutí:** příprava režimu 0 ms, první `view.sync` ~0,69 s se studenou i zahřátou cache.
  Jeden snímek po přepnutí trval po `pm clear` 8 465 ms, se zahřátou cache 188 ms. Jde tedy
  o práci při prvním kreslení s prázdnou cache, prakticky jistě překlad shaderů. Neoptimalizováno.
- **G73:** výkon se neopakoval. Vzhled zvířátek v pevných částech tehdy ověřit nešel;
  doplňuje ho část D níže.

### Doporučený výchozí limit

- **Galaxy Tab A7: 16.** Do 16 postav se hýbou všechny za nejvýš ~0,5 ms; ve velkém světě
  drží přírůstek kolem 1,7 ms. Limit 8 by ušetřil už jen 0,6 ms. Limit 32 stojí o 0,8 ms víc
  a je obhajitelný také.
- **Moto G73: 32** (změřeno dříve, P95 21–22 ms).
- Hra má jeden společný limit (`person_walk_max_animated = 32`); rozdílná hodnota podle
  zařízení by vyžadovala malou změnu produkčního kódu. Animace tehdy zůstávaly výchozí
  vypnuté; výchozí zapnutí zavádí část A níže.

## Závěrečná integrace před 0.36.0 (A–D, 2026-12-12)

### A Produkční konfigurace (`989c98f`)

- `RenderOptions.gameplay()` (výchozí herní profil) zapíná obě skupiny s technikou `auto`;
  holé `new()` a `diagnostic()` zůstávají vypnuté. Explicitní nastavení má přednost.
- Výchozí limit podle zařízení přes `DeviceProfile.default_walk_limit()`: Android +
  přesné `ADRENO610` → 16, jinak 32 (G73, PC, neznámá zařízení).
- Testy v `character_lod_checks`/`painted_view_checks`; sada `view` PASS, 5735 kontrol
  (`%TEMP%\vlacky-tests-4d5af38e0daf49d28536aa957a2fa9ea\results.json`). Full neběžel.

### B První spuštění shaderů na A7 ve skutečné hře

Skutečná hra v benchmarkovém balíčku `cz.vlacky.hra.benchmark` (debuggable export
release klíčem podepsaný přes apksigner; nástroj: `tools/android.ps1 -GameBenchmark`),
seed svět přes `run-as` do `files/world.json`: minimální svět se dvěma domy a klikatou
pěšinou 7221 jednotek (~103 s chůze), 2 lidé + pes + králík s obnovenou chůzí po načtení.
Dočasná instrumentace `WALKLOAD_*` v `scripts/main.gd` (po měření revertována; strom
produkčního kódu je od `989c98f` beze změny). Vstup do 3D a chase kamera na psovi přes
picker. Surové logy: `%TEMP%\vlacky-character-art-vi-integration\first-enable\cold-godot.log`
a `warm-godot.log`, semínko `seed-world.json`, snímky `cold-picker.png` a `cold-chase-dog.png`.

| Fáze | Cold (`pm clear`) | Warm (cache zůstává) |
|---|---|---|
| spuštění procesu → `WALKLOAD_READY` (host, vč. detekce v logu) | 9,2 s | 7,8 s |
| načtení v aplikaci (`load_ms`) | 226 ms | 222 ms |
| vstup do 3D (ťuknutí → `ENTER3D`, host) | ~0,3 s | ~0,3 s |
| první držitelé (max. snímek fáze do prvního člověka + zvířátka) | 3930 ms | 86 ms |
| celá první 3D fáze (max. snímek do návratu na mapu) | 4927 ms | 86 ms |
| opakovaný vstup do 3D (max. snímek) | 33 ms | 35 ms |

`since_enter_ms` u prvních držitelů byl cold 39,4 s a warm 4,0 s; cold hodnota zahrnuje
prodlevy asistovaného měření (picker, snímky), teplý běh stejné kroky automatizovaně
udělal za 4 s. Rozhodující je max. snímek: studený běh zamrzne na ~3,9 s už před prvním
držitelem a nejdelší snímek fáze je 4927 ms; teplý běh má ve všech fázích nejvýš 86 ms.
Jde tedy o studenou kompilaci shaderů při prvním kreslení 3D a při prvním nasazení
držitelů, ne o samotnou animaci. Ve fixture světě dříve naměřeno ~8,5 s; číslo závisí
na velikosti světa a není s minimálním světem přímo srovnatelné.

**Návrh přípravy shaderů (neimplementováno):** během načítání hry (po aplikování světa,
před prvním zobrazením) postavit 3D pohled a v odlehlém `SubViewport` vykreslit
walk materiály obou skupin na figurínu (shader človíčka + zvířátka), pár snímků.
Místo: načítací větev v `scripts/main.gd` těsně před hlášením připravenosti, reuse
`ViewMode._prepare` cest. Cena: načítání delší asi o 4–5 s na A7 (jen studeně; teplý
běh bez kompilace). Přínos: vstup do 3D a první držitelé bez několikasekundového
zamrznutí. Ověření: toto měření zopakovat; očekáván max. snímek fáze vstupu řádu warm
hodnot (<200 ms) a load_ms vyšší zhruba o ušetřený čas. Žádná nová infrastruktura
nad jeden úsek v načítání.

### C Rozlišení A7 (zavedeno `dad0aac`)

Nadhled 80 % původního základu, kabina beze změny, frame guard zůstává a zmenšený nadhled
stáhne nejníž na 70 % původního základu (kroky 0,8 → 0,7 → 0,7, nikdy 0,56). Ostatní
zařízení, UI a 2D mapa beze změny. Pravidlo je v `scripts/device_profile.gd`
(`overview_share`, jen přesný název `ADRENO610`), výpočet v `ViewMode.scaled_factor()`.

| A7, logické plátno 1280×768 | dřív | teď | údaj ve hře |
|---|---|---|---|
| nadhled v pohybu a zblízka | 1280×768 | 1024×614 | 51 % |
| vzdálený nadhled v klidu | 1600×960 | 1280×768 | 64 % |
| kabina postavičky | 1280×768 | 1280×768 | 64 % |
| kabina lokomotivy v klidu | 1600×960 | 1600×960 | (80 %, na tabletu neprošlo) |

„Údaj ve hře“ je podíl z 2000 px šířky displeje (přepínač „FPS · 3D %“). První tři řádky
ověřeny na tabletu v testovacím balíčku z `dad0aac`
(`%TEMP%\vlacky-character-art-vi-integration\res\a7-*.png`), lokomotivu kryje jen test
`view` (v testovacím světě není vlak).

- Nejhlubší krok guardu v nadhledu už rozlišení nemění, takže návrat z něj trvá o jedno
  klidné okno (nejméně 15 s) déle.
- `-HitchViewportScale` dál násobí původní rozlišení jako ve Maintenance VII; hodnota 1
  znamená nezadáno, tedy herní nastavení (v nadhledu A7 80 %).

Porovnání ze snímků VII-C (archiv `%TEMP%\vlacky-vii-summary-data\maintenance-vii-a7-artifacts.zip`
rozbalen do prázdného `%TEMP%\vlacky-character-art-vi-vii-c\extract\`): stejné výřezy
v nativních pixelech 100/80/70 % v `%TEMP%\vlacky-character-art-vi-vii-c\porovnani\detail-100-80-70.png`
(nadhled/detail, lidé a zvířátka u trati) a `cab-100-80-70.png` (kabina lokomotivy).
Kabina: stejná scéna, v 70 % hrany měkčí, ale trať i okolí zůstávají čitelné. Detail:
ramena VII-C vznikla v oddělených bězích, postavy se mezi snímky pohnuly; výřez je
stejný, ostrost kolejnic a pole jde porovnat, polohy figur ne.

### D Vzhled na G73 (pevné části, jen vzhled)

Skutečná hra v balíčku `cz.vlacky.hra.benchmark` na Moto G73 `<G73 serial>`, normální herní
kamera, svět se všemi pěti zvířaty (kočka, pes, želva, jelen, králík) jdoucími po cestách
k domům. Sestavení z `989c98f`, tedy před sloučením nižších mostů (svět mosty nemá).
Výkon se neměřil. Snímky vznikly jen s ověřeným popředím testovací aplikace, v
`%TEMP%\vlacky-character-art-vi-integration\check\`.

- **Ověřeno:** ve 3D přehledu se kreslí všech pět druhů a mezi snímky se posouvají po cestě
  (`n3d-a.png`, `z1.png`, souhrn `g73-walk-stop.png`). Po dojití vejdou do domů (`e1.png`).
- **Neověřeno na G73:** figurky jsou v přehledu jen několik pixelů, takže pohyb nohou a
  tlapek ani dosednutí do klidu posoudit nejde. Dosednutí kryjí testy v
  `character_lod_checks`, pohyb po druzích ukazuje PC náhled vynucených pevných částí
  `..\g73\pc-preview-rigid.mp4` (1200×540, není to zařízení).
- Starší videa z kabiny figurky (`..\g73\g73-rigid-*.mp4`) chůzi nedokládají: oko je uvnitř
  nebo těsně u hlavy a nohy jsou mimo záběr.
- **Kamera za figurkou** se vrací do nadhledu, když figurka vejde do domu
  (`scripts/rail_feature.gd` nastaví `play_slot = "home"`, `world_state.gd` vnitřní figurky
  do 3D neposílá). Není to chyba animace, chová se stejně se zapnutou i vypnutou.
- **Pauza rozejitou figurku nezastaví:** chůze po trase běží přes tween v
  `scripts/cargo.gd`, takže figurka po pozastavení dojde (na G73 potvrzeno). Nové vycházky
  se při pauze nezahajují. Stejné chování má `main`; s animací nohou je nápadnější.

### E Stav před vydáním 0.36.0

- **Návaznost na `main`:** `b5e7fee` sloučen (`a476a57`). Konflikt jen v `CHANGELOG.md`
  (ponechány obě položky, nový úvodní řádek). Jedna kontrola z VII-D měla práh naladěný na
  starou výšku mostu nad jezerem (1,20 → 1,14); upravena z 0,3 na 0,2, s přejezdem je
  v témže bodě pod 0,05, takže dál hlídá přepočet cache.
- **Závěrečný Full** na `977aa22` (po zavedení rozlišení A7): 14 sad, **11 027 kontrol,
  0 selhání**, 130 s (`%TEMP%\vlacky-tests-969153f3361a4be2aee6def7da1b58e0\results.json`).
  Dřívější údaj „13 sad“ byla chyba v počítání, organizace testů se od VII neměnila.
  Pokus na `5ca4320` spadl na časovém limitu sady `view` (90 s) při souběžném měření na
  stejném PC; na volném počítači `view` trvá 73 s.
- **Nezávislé review** produkčního diffu `874f81f..0b6e250` (Antigravity Claude Sonnet 5.5
  Medium, stejná modelová rodina jako vedoucí, jen čtení): 0 × P1, 0 × P2, 3 × P3 (zastaralé texty o limitu 32, komentář
  k apksigneru, `-GameBenchmark` s `-Release`), opraveno v `84a12ba`. Sloučení `main` po
  review nezávisle posouzeno nebylo, kryje ho jen Full.
- **Výchozí profily:** A7 (`ADRENO610`) 16, G73, PC a neznámá zařízení 32; technika `auto`.
- **Cílené review** posledních produkčních změn a sloučení `main` (Codex Sol 6.2 Medium,
  jen čtení, na `dad0aac`): 0 × P1, 0 × P2, 2 × P3. Pozdní odmítnutí `-GameBenchmark
  -Release` opraveno. Pomalejší návrat ostrosti v nadhledu A7 po hlubokém kroku guardu je
  známé omezení: guard navíc může delší čekání zdvojnásobit, i když se rozlišení mezitím
  nezvedlo. Guard zůstal podle zadání beze změny.
- **Odloženo do plánu:** příprava shaderů proti zamrznutí při prvním vstupu do 3D a
  pozastavení rozejitých postaviček a dalších pohybů řízených tweeny.
- **Schváleno uživatelem:** obraz na A7 s novým rozlišením a sloučení do `main`.
- **Čeká na rozhodnutí:** vydání 0.36.0.

#### Výkon A7: závěrečné hodnocení

Platí závěrečné společné měření [Maintenance VII](maintenance-vii-summary.md): testovací
balíček, produkční stíny a MSAA, vypnutý frame guard, limit 16 se shadery.

| Pohled | 3D buffer | P95 / P99 |
|---|---|---|
| nadhled (běžná scéna) | 1024×614 | 25,6 / 26,9 ms |
| kabina lokomotivy | 1600×960 | 31,5 / 34,5 ms |
| hustý animovaný dav (24 lidí, 12 zvířat) | 1024×614 | 26,4 / 27,9–28,0 ms |

Všechny tři jsou pod cílem 40 ms. **Jde o benchmarkovou konfiguraci, ne o změření produkčního
sestavení:** hra má guard zapnutý; vzdálený nadhled v klidu kreslí 1280×768, což v této
konfiguraci měřeno nebylo; rozlišení se tehdy zadávalo diagnostickým faktorem a od měření
přibyly nižší mosty a `dad0aac`. Po zavedení se výkon znovu neměřil.
