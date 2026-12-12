# Character Art VI-Integration I — společná animace človíčků a zvířátek

Stav k 2026-12-12: větev `experiment/character-art-vi-integration`, změřená na PC, Galaxy Tab A7
a Moto G73. G73 limit splnil, A7 ne (nesplní ho ani se statickými postavami).
Závěrečná integrace před 0.36.0 (části A–D níže): animace jsou ve hře výchozí zapnuté
(`auto`, limit A7 16 / ostatní 32, commit `989c98f`) a `CHANGELOG.md` má položku v `[Nevydáno]`.
Do `main` se nic neslučovalo, verze, tagy ani CI se neměnily.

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

- A7 nesplňuje 40 ms ani s 8 postavami bez animace (P95 ~57 ms); příčina chvostu neurčena,
  s počtem postav neroste.
- Úplně první zapnutí shaderu na A7 (prázdná cache) zastaví obraz na ~8,5 s.
- Vzhled pevných částí na G73 ověřen skutečnou hrou na displeji (část D níže); sonda na
  displej 3D nekreslí a readback je bílý, takže k dalšímu ověření nestačí.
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
.\tools\character-walk-android.ps1 -Device R9TR30LB53J -KeepInstalled -WalkMode joint -WalkLimit 32 -TimeoutSeconds 900
.\tools\character-walk-android.ps1 -Device ZY22HCGNVX -KeepInstalled -WalkMode jointr -WalkLimit 32 -TimeoutSeconds 900
.\tools\character-walk-android.ps1 -Device ZY22HCGNVX -KeepInstalled -WalkMode joint -WalkLimit 32 -TimeoutSeconds 900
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

### C Návrh rozlišení A7 (jen návrh, výchozí rozlišení se nemění)

Dnes (`scripts/view3d/view_mode.gd`, `current_render_factor()`): `scale_cap` →
`render_factor` → `max(0.5, automatic × frame_guard.scale())`, kde automatic je pro A7
(Adreno 610) za pohybu 1,0 a v klidu 1,25 (plus faktor mlhy 0,85), strop je pixel ratio.
Logické plátno na A7 je 1280×768 (`expand`), okno 2000×1200.

Návrh pro A7 (`ADRENO610`) odděleně podle režimu pohledu, jinak beze změny:

- Nadhled (LANDSCAPE): faktor 0,8 vůči pohyblivému základu 1,0 → fyzicky 1024×614
  (v klidu 1,25 × 0,8 = 1,0 → 1280×768).
- Kabina (CAB): základ beze změny (pohyb 1,0 → 1280×768; klid lokomotivy 1,25 →
  1600×960, tedy „100 % kabina“ tak, jak je dnes).
- Frame guard zůstává funkční (stejné kroky `frame_guard.scale()`); jeho nouzové
  minimum 70 % se nově vztahuje k příslušnému původnímu základu režimu, ne jako
  násobek 80 %: účinný faktor = `clamp(base × mode_factor × guard_scale, 0.7 × base,
  base × mode_factor)`. V nadhledu tedy nikdy nevznikne 0,8 × 0,7 = 0,56 (717×430);
  minimum je 0,7 × základ (896×538 za pohybu, 1120×672 v klidu). Pro ostatní zařízení
  se guard i faktor nemění (minimum zůstává absolutních 0,5 jako dnes).
- UI a 2D mapa se škálováním 3D `SubViewport` nemění (plné rozlišení dál); jiná
  zařízení beze změny. Implementace později: tabulka v `scripts/device_profile.gd`
  (faktor nadhledu pro `ADRENO610`) + větev v `current_render_factor()` + testy
  v sadě view. Teď se nic z toho nezavádí.

Porovnání ze snímků VII-C (archiv `%TEMP%\vlacky-vii-summary-data\maintenance-vii-a7-artifacts.zip`
rozbalen do prázdného `%TEMP%\vlacky-character-art-vi-vii-c\extract\`): stejné výřezy
v nativních pixelech 100/80/70 % v `%TEMP%\vlacky-character-art-vi-vii-c\porovnani\detail-100-80-70.png`
(nadhled/detail, lidé a zvířátka u trati) a `cab-100-80-70.png` (kabina lokomotivy).
Kabina: stejná scéna, v 70 % hrany měkčí, ale trať i okolí zůstávají čitelné. Detail:
ramena VII-C vznikla v oddělených bězích, postavy se mezi snímky pohnuly; výřez je
stejný, ostrost kolejnic a pole jde porovnat, polohy figur ne.

### D Vzhled na G73 (pevné části, jen vzhled)

Skutečná hra (benchmark balíček) na Moto G73 `ZY22HCGNVX`, seed svět s 2 lidmi a všemi
pěti zvířaty (kočka, pes, želva, jelen, králík) chodícími stejnou trasu; žádné měření
výkonu. Držitelé pevných částí se potvrdili v každém běhu (`WALKLOAD_FIRST_PERSON` /
`WALKLOAD_FIRST_ANIMAL`, log `%TEMP%\vlacky-character-art-vi-integration\g73\g73-godot.log`).
Každý snímek i video jen s ověřeným popředím benchmarku před i po; domovská obrazovka
se nezaznamenala. Média v `%TEMP%\vlacky-character-art-vi-integration\g73\`:

- `g73-rigid-final.mp4` (25 s): člověk z kabiny zezadu při chůzi (svět utíká kolem,
  ruce/trup se hýbou pevně), pes z kabiny pohledem dozadu (hlava a hřbet psa,
  želva za ním), zastavení pauzou.
- `g73-rigid-animals2.mp4` (27 s): jelen z kabiny vpřed a pohledem dozadu, želva
  jdoucí mezi jeleními nohami, pohledy po cestě.
- `g73-rigid-animals-final.mp4` (29,6 s, pozdější běh): pes, králík a kočka z kabiny,
  u každého pohled vpřed a pohledem dozadu, dál zastavení pauzou. Druh je v každém
  segmentu potvrzen ikonou zvířete na tlačítku subjektu (barvy pickeru změřeny z
  `g73-picker2.png`; řádek 1: osoba, osoba, kočka, pes; řádek 2: želva, jelen, králík).
  Segment psa v dřívějším `g73-rigid-final.mp4` byl podle této evidence nejednoznačný
  a tento běh ho nahrazuje.
- Snímky: `g73-cab-person.png` (člověk kráčí, dům vpředu), `g73-cab-dog-back.png`
  (pes + želva za ním), `g73-cab-cat3-back.png` (ověřitelný rigidní švih paže člověka
  a druhý člověk na cestě vpředu), `g73-picker2.png` (všech 7 figur v pickeru),
  `g73-3d-overview2.png` (přehled s chůzí na cestě), `g73-cab-dog-real-back.png`
  (pes na cestě pohledem dozadu, ikona psa), `g73-cab-rabbit-real.png` (pohled vpřed
  z výšky očí králíka nad cestou, ikona králíka), `g73-cab-cat-real-back.png`
  (tvářička kočky pohledem dozadu, ikona kočky), `g73-cab-paused5.png` (zastavení
  pauzou u kočky).

Rozběh: figurky se rozcházejí hned po načtení (video začíná už za chůze); zastavení
ukazují pauzové snímky (`g73-cab-paused.png`, `g73-cab-paused2.png`,
`g73-cab-paused3.png`) a dorazivší figurky u domu v přehledu.

Nálezy a meze části D:

- **Chase kamera na figurce** (tlačítko volantu „pohled za postavičkou“) se na obou
  zařízeních do ~2 s vrací do nadhledu; držitelé v tom okně stihnou vzniknout
  (proto `FIRST_*` v logu), ale ustálený záběr z ní není. Pravděpodobné místo je
  fallback v `ViewMode._update_camera()` pro CAB při `current_vehicle() == null`
  po `apply_chase()`. V této etapě neopravováno (jen vzhled); je to kandidát na
  opravu před 0.36.0, protože hráč chase na postavičce jinak nepoužije.
- Kabina figurky drží stabilně, ale oko je těsně u hlavy: vlastní tělo vyplní většinu
  záběru a nohy jsou z velké části mimo. Rigidní švih paží je ve videu vidět
  pohybem světa a končetin nad tělem; nohy v ustáleném snímku dobře neposoudím.
- Všech pět druhů je doloženo: lidé, želva a jelen v dřívějších bězích, pes, králík
  a kočka v ikonou ověřeném běhu výše (držitelé v logu `since_enter_ms=6167`,
  nejdelší snímek prvního držitele 110,3 ms). Záběry nejsou ideální: kabina vpřed
  u psa a kočky sedí uvnitř geometrie vlastní hlavy, takže použitelné jsou pohledy
  dozadu; u králíka pohledem dozadu vyplní záběr většinou nohy držící osoby, ale
  pohled vpřed z jeho výšky očí je čistý. Pohyb chůze je patrný ve videu (svět utíká
  kolem a končetiny se střídají), v ustáleném snímku se bez sousedního snímku
  neprokazuje.
