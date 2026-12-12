# Character Art VI-Integration I — společná animace človíčků a zvířátek

Stav k 2026-12-12: větev `experiment/character-art-vi-integration`, připravená na mobilní ověření.
Animace človíčků i zvířátek zůstávají **výchozí vypnuté**. Do `main` se nic neslučovalo,
verze, tagy, CI ani `CHANGELOG.md` se neměnily. Hráč při výchozím nastavení změnu nepozná.

## Revize a vstupy

- Základ `experiment/character-art-vi-animation` @ `0ee8fc9` (VI-A5 limit, opravená sonda `1bbad48`).
- Merge `e7ab25d`: VI-B @ `03f9896` (textově čisté).
- Merge `18ff978`: VI-C @ `8a05009`. Tento merge commit obsahuje vedle vyřešení konfliktu i
  integrační změny (limit, cache, ledger), protože se překrývaly na stejných místech.
- Poslední změna produkčního kódu `3288ace`, poslední commit kódu a nástrojů `2d2445c`;
  následující commit je jen dokumentace a výsledky.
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

- Mobilní výkon společné scény není změřen. Mobilní shader zvířátek není ověřen vůbec,
  PowerVR jen bránou na PC.
- Pevné části na slabém zařízení: téměř dvojnásobek draw calls v měřené scéně a jednorázové
  zaškubnutí, když se najednou dělí mnoho meshů (desítky ms na PC, na mobilu neměřeno).
- Změna limitu 0 ↔ nenula a změna techniky přestaví modely v jednom snímku. Hra pro to nemá
  ovládání; `_apply_subject` na každý nový model (už v `main`) tu cenu zvyšuje.
- Materiál zvířete se hledá jednou za druh a průchod se složením řetězcového klíče
  (nejvýš šest malých alokací za snímek, P3).
- Známý rozdíl odstínu ručního shaderu proti standardnímu materiálu (VI-B) trvá.

## Ukázka

`%TEMP%\vlacky-character-art-vi-integration\06-joint-animation.mp4` (18 s, shader, natočeno na
produkčním kódu `3288ace`), snímky `03-joint-scene.png` a `04-joint-scene-closeup.png` tamtéž.
Scéna je z benchmarku: figury chodí rovně, i přes potok.

## Závěrečné mobilní ověření (návrh, čeká na schválení)

Sonda sama přepíná statiku a animaci v pořadí A/B/B/A (segmenty 25 s), projde limity
32/16/8/0/32 a uloží záběr zvířete zblízka. Wrapper selže, když dav opustí záběr nebo se
poruší invariant instancí. Benchmark zůstává nainstalovaný (`-KeepInstalled`), jen SDK `adb`.

```powershell
# Galaxy Tab A7: shader proti statice
.\tools\character-walk-android.ps1 -Device R9TR30LB53J -KeepInstalled -WalkMode joint -WalkLimit 32 -TimeoutSeconds 900
# Moto G73: pevné části proti statice
.\tools\character-walk-android.ps1 -Device <id G73> -KeepInstalled -WalkMode jointr -WalkLimit 32 -TimeoutSeconds 900
# Moto G73: požadavek shader musí spadnout na pevné části (VLACKY-5)
.\tools\character-walk-android.ps1 -Device <id G73> -KeepInstalled -WalkMode joint -WalkLimit 32 -TimeoutSeconds 900
```

| Co | Kritérium |
|---|---|
| A7 P95 celého snímku | ≤ 40 ms; vždy uvést i přírůstek proti statice z téhož běhu |
| G73 P95 celého snímku | ≤ 33,3 ms; vždy uvést i přírůstek proti statice |
| Limity a uvolňování | 0 chyb alokace, fyzické ≤ držitelé ≤ limit v každém kroku, po 0 žádné instance |
| Zvířecí shader na A7 | uživatel posoudí `closeup-animal.png`; chybějící nebo deformované díly = neprošlo |
| G73 fallback | `effective_mode=rigid`, žádné walk materiály, bez pádu |

Když G73 limit 32 nesplní, zopakovat `jointr` s `-WalkLimit 16`. Výchozí zapnutí animace a
limit podle zařízení se rozhodnou až z těchto čísel.
