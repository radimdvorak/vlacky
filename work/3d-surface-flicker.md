# Přeblikávání vody a polí ve 3D nadhledu

**2026-11-22**, větev `experiment/surface-flicker` z `main` (`5cab807`). Měřeno na PC (RTX 4060 Laptop, Compatibility/OpenGL, 1280 × 720, MSAA 2×) a na **Galaxy Tab A7 (SM-T500, Adreno 610)** v izolovaném benchmark APK; Moto G73 nebyl připojený, takže telefon ověřený není. Na tabletu se obraz kreslí 1280 × 768 při pohybu (faktor 1,0) a 1600 × 960 ve stání (faktor 1,25); snímky obrazovky jsou 2000 × 1200.

## Souhrn

Příčina je **přesnost hloubkového bufferu**, ne materiál vody ani orientace trojúhelníků. Nadhled měl `near = 0,05` a `far = 250–450`; v takovém rozsahu 24bitová hloubka na 100 jednotkách nerozezná ani 1,2 cm a vrstvy vody leží 1,5 mm od sebe. Při zoomu se proto hladina přebarvuje po pruzích a dlaždicích.

- **Oprava:** nadhled používá `near = 0,5` (kabina dál `0,05` pro tělo vozidla) a vrstvy vody mají 10mm odstupy místo 1,5 mm.
- Hladina je po opravě jednolitá: podíl pixelů, které se změní mezi dvěma blízkými polohami zoomu, klesl z **0,58 / 0,43 / 0,44 / 0,65** na **0,04 / 0,04 / 0,00 / 0,00** (55 / 100 / 130 / 150 jednotek).
- **Na Galaxy Tab A7 je oprava ověřená:** pomalý i rychlý zoom nad jezerem, potokem a polem, přiblížení na 6 jednotek, kabina, voda u mostů a nejvzdálenější voda velkého světa (252,9 jednotek; synteticky 333,3) jsou bez přeblikávání. Podrobnosti a tabulky níže.
- U polí oprava odstranila hloubkovou část (0,52 → 0,25 ve 130 jednotkách); zbytek je aliasing drobných brázd a řádků, který existuje i zblízka. Ten se záměrně neopravoval bez vizuálního schválení.
- Vzhled se nemění: při stejné kameře se liší 0,1–0,2 % pixelů (přesně tam, kde dřív bojovaly vrstvy, a pohybující se vozidla). Čtyři období, blízký i široký pohled jsou bez artefaktů.
- Cena: žádné nové draw calls ani geometrie; měření snímků je v rozptylu opakovaných běhů.

## Reprodukce

Nástroj `tools/surface_flicker_probe.gd` postaví do demo světa **izolované jezero** (24úhelník s poloměry 190 × 115 mapových jednotek) a **hustý blok pole** 16 × 8 buněk daleko od domků a mostů. Uvnitř oblasti měří dva podíly pixelů:

- **pair** – pixely, které se změní mezi dvěma polohami zoomu vzdálenými 0,35 jednotky; hladká plocha se má změnit minimálně, z-fighting přeblikne velké plochy;
- **speckle** – pixely odlišné od obou vodorovných sousedů v jednom snímku; hladká plocha jich má málo, z-fighting a podpixelové brázdy mnoho.

```powershell
$godot = "C:\Users\drad\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
$out = Join-Path $env:TEMP "vlacky-flicker"
& $godot --path . --audio-driver Dummy --script res://tools/surface_flicker_probe.gd -- `
    "--out=$out" "--variants=old,gap10,near05_old_gap,base" "--distances=55,100,130,150"
```

Varianty: `old` = původní 1,5mm vrstvy a `near 0,05`; `gap10` = jen 10mm vrstvy; `near05_old_gap` = jen nový near; `base` = obojí (oprava). `--seasons=summer,spring,autumn,winter` přidá snímky jezera ve čtyřech obdobích, `--poses=lake,field` omezí scénu. Na konci nástroj vždy zkouší, co by uřízl větší near.

Stejné polohy, metry a snímky umí i runner, který pohání tabletový profil:

```powershell
$godot = "C:\Users\drad\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
$out = Join-Path $env:TEMP "vlacky-surface-runner"
& $godot --path . --audio-driver Dummy --script res://tools/surface_flicker_runner.gd -- `
    "--out=$out" "--surface-world=$env:LOCALAPPDATA\Vlacky\benchmarks\large-3d.world.json"
```

`--surface-world` se záměrně nejmenuje `--world`, protože `--world` si přebírá sám `Experiment` a nahradil by demo. Bez argumentu běží jen demo, s `--demo` jen demo (bez velkého světa).

Pro ověření, že větší near nic neořezává, nástroj na vzdálenost 6 jednotek vykreslí tutéž scénu s `near` 0,05 / 1,0 / 1,5 / 3,0. Rozdíl mezi sousedními snímky je stejně velký jako mezi libovolnými dvěma (1,4 % pixelů, hlavně pohybující se vozidla), takže ani `near 3` nic neodřezává; `0,5` má velkou rezervu.

## Naměřené hodnoty

Podíl změněných pixelů (`pair`) v oblasti jezera, stejné polohy kamery a světlo:

| Varianta | 55 | 100 | 130 | 150 |
|---|---:|---:|---:|---:|
| `old` – 1,5 mm vrstvy, `near 0,05` | 0,577 | 0,433 | 0,443 | 0,648 |
| `gap10` – jen 10mm vrstvy | 0,035 | 0,500 | 0,300 | 0,648 |
| `near05_old_gap` – jen `near 0,5` | 0,032 | 0,048 | 0,014 | 0,019 |
| `base` – obojí | **0,035** | **0,038** | **0,000** | **0,000** |

Samotné větší odstupy nestačí: od 100 jednotek je i 10 mm pod rozlišením bufferu. Samotný `near 0,5` hladinu srovná; 10mm odstupy dávají rezervu pro 24bitovou hloubku na tabletu, kde se přesná šířka bufferu nedala změřit.

Pole, stejná metrika:

| Varianta | 55 | 100 | 130 | 150 |
|---|---:|---:|---:|---:|
| `old` | 0,327 | 0,342 | 0,521 | 0,403 |
| `near05_old_gap` | 0,293 | 0,251 | 0,248 | 0,247 |
| `base` | 0,293 | 0,246 | 0,239 | 0,247 |

`speckle` polí zůstává 0,35–0,69 i po opravě a je stejný v 55 jednotkách, kde je hloubka přesná. Skrytí pruhovaných dlaždic sníží `speckle` ve 100 jednotkách z 0,62 na 0,42, skrytí řádků plodin samo jen na 0,60; zbytek je tedy aliasing podpixelových brázd a řádků, ne z-fighting. Bez schválení vzhledu se nemění.

## Výpočet

Pro 24bitovou hloubku a standardní projekci je krok hloubky v vzdálenosti `d` přibližně `d² / (near · 2²⁴)`:

| `near` | 55 | 100 | 130 | 150 |
|---|---:|---:|---:|---:|
| 0,05 | 3,6 mm | 11,9 mm | 20,1 mm | 26,8 mm |
| 0,5 | 0,36 mm | 1,19 mm | 2,01 mm | 2,68 mm |

Původní vrstvy vody dělilo 1,5 mm – na 55 jednotkách už pod krokem hloubky. Dlaždice pole leží 10 mm nad podkladovou deskou, takže od ~100 jednotek bojovaly také. Nové odstupy 10 mm jsou při `near 0,5` na 150 jednotkách 3,7× nad krokem hloubky. `far` se s zoomem mění (250 → 450), ale přesnost určuje `near`; jeho vliv se v A/B neprojevil.

## Co bylo vyloučeno

- **Lesk vody:** varianta `no_gloss` (roughness 1, metallic 0) dala stejná čísla jako stejná geometrie s leskem (0,127 vs 0,127 ve 100 jednotkách v první sérii). Odlesky flicker nezpůsobují.
- **Normály a winding:** všechny vodní trojúhelníky mají normálu nahoru a materiál `CULL_DISABLED`; chybné pořadí by se projevilo chybějící nebo tmavou plochou, ne přeblikáváním. Ve snímcích nic takového není.
- **Překryv vrstev sám o sobě:** větší odstupy bez změny `near` flicker jen zmenšily, neodstranily (tabulka výše).
- **Dynamické rozlišení:** na PC probe jede s pevným faktorem, takže ho neměřil. Na A7 se při gestu kreslí 1,0 a po zastavení 1,25; to může způsobit jedno znatelné zostření po zoomu, ale ne průběžné přeblikávání hladiny. Zůstává otevřené.

## Oprava

- `scripts/view3d/view_mode.gd`: `LANDSCAPE_NEAR = 0,5`, `CAB_NEAR = 0,05`; `_update_camera` je nastavuje podle režimu. Nadhled se nikdy nepřiblíží víc než 6 jednotek a kamera je vždy 0,85 × vzdálenost nad ohniskem, takže 0,5 nic neořezává; kabina potřebuje 0,05 kvůli tělu vozidla před okem.
- `scripts/view3d/scenery.gd`: `water_layer_heights = [-0,001; 0,009; 0,019]` (břeh, mělčina, hluboká voda). Mění se jen výška prezentace, uložená geometrie ani pravidla ne. Žádné nové draw calls.
- `tests/painted_view_checks.gd`: kontrola, že nadhled má `near >= 0,25`, vrstvy mají aspoň 8mm odstup a krok 24bitové hloubky na 150 jednotkách je pod polovinou odstupu; kabina si drží `near <= 0,1`.

## Ověření

- `tests/run.ps1 -Suite view`: 409 kontrol, 0 selhání.
- `tools/experiment-3d.ps1 -Test -Capture`: 150 kontrol, 0 selhání, 19 skutečných snímků; overview, close-zoom, kabina, čtyři období, déšť, mlha bez artefaktů.
- Čtyři období jezera z probe: v létě, na jaře a na podzim modrá hladina s písečným břehem a světlou mělčinou, v zimě bledá ledová plocha; stejné rozvržení jako před opravou.
- Srovnání stejné kamery před/po: 0,13–0,22 % změněných pixelů u jezera, 0,07–0,08 % u pole (přebojované plochy a pohyb vozidel).
- Výkon (PC, `benchmark.gd --camera --uncapped`, průměr celého snímku): před 2,32–2,63 ms, po 1,67–1,89 ms v prvním běhu a 2,26–2,56 ms v opakování stejného kódu. Rozptyl mezi dvěma běhy téhož kódu (až 0,7 ms) je větší než rozdíl před/po; draw calls a primitiva se nemění, takže oprava nemá měřitelnou cenu.

## Ověření na Galaxy Tab A7

Zařízení `R9TR30LB53J` (SM-T500), izolovaný balíček `cz.vlacky.hra.benchmark`, skutečné vykreslování hry (`render_profile = ""`, model LOD i stínové masky podle zařízení, dynamická pojistka zapnutá). Svět: `large-3d.world.json` z benchmarků. Profil `surface_flicker` postaví demo i velký svět, změří statické polohy (pair/speckle), provede pomalý (150 snímků) a rychlý (20 snímků) zoom nad jezerem, potokem a polem, zaznamená každou změnu rozlišení a uloží snímky obrazovky.

```powershell
.\tools\experiment-3d-android.ps1 -Device R9TR30LB53J -KeepInstalled `
    -Profile surface_flicker -Fixture stress `
    -WorldFile "$env:LOCALAPPDATA\Vlacky\benchmarks\large-3d.world.json"
```

**Voda** (pair / speckle, produkční nastavení; „staré“ je stejná scéna s vynuceným `near 0,05`):

| Scéna | Vzdálenost vody | pair | speckle | staré pair |
|---|---:|---:|---:|---:|
| velký svět, jezero zblízka | 7,9 | 0,000 | 0,000 | – |
| velký svět, jezero | 21,0 | 0,000 | 0,000 | – |
| velký svět, jezero | 196,9 | 0,009 | 0,027 | 0,095 |
| velký svět, druhé jezero za ohniskem | **252,9** | **0,023** | **0,056** | **0,285** |
| synteticky, voda za 300 | **333,3** | **0,018** | **0,062** | **0,132** |
| velký svět, voda u mostu | 15,7 | 0,035 | 0,002 | – |
| demo, jezero (v záběru i most) | 196,9 | 0,020 | 0,200 | 0,373 |
| demo, voda u mostu | 15,7 | 0,108 | 0,011 | – |

- **Nejvzdálenější skutečně viditelná voda** v tomto světě je druhé jezero za ohniskem ve vzdálenosti **252,9 jednotek**; je čisté (pair 0,023, speckle 0,056, starý near 0,285). Zvětšený výřez jezera je jednolitě modrý.
- **Syntetická poloha 333,3 jednotek** (kamera 212, tedy nad herním limitem 150) zůstává čistá: pair 0,018, speckle 0,062; starý near dává pair 0,132. Desetimilimetrové odstupy tedy na Adrenu 610 stačí i za 300 jednotkami. V běžném hraní tato vzdálenost nenastane – `_distance_limit` je 150 a svět je menší – takže ji ber jako rezervu, ne jako herní scénu.
- Demo jezero má v měřeném obdélníku i silniční most a břeh, proto je jeho `speckle` vyšší; samotná hladina a most jsou bez pruhů.
- **Přiblížení:** nejbližší nadhled (6 jednotek) a kabina (`near 0,05`) prošly bez artefaktů; voda u mostů a silnic je čistá.

**Dynamické rozlišení:** při pohybu je faktor **1,0** (1280 × 768), po zastavení **1,25** (1600 × 960); změna proběhne po 500 ms klidu a dalších ~1,3 s čekání. Všechny statické metry jsou měřené ve stání (1,25) a nejbližší polohy při pohybu (1,0); ani v jednom stavu se hladina netřese. Při rychlém zoomu se na prvním snímku objeví ještě předchozí ostrý faktor a hned se přepne na 1,0 – je to stávající chování pojistky, ne artefakt vody.

**Snímky během zoomu** (čas celého snímku, skutečný provoz):

| Svět / zoom | snímků | průměr | P95 | max |
|---|---:|---:|---:|---:|
| demo, jezero pomalu | 150 | 16,4 ms | 17,4 ms | 19,9 ms |
| demo, jezero rychle | 20 | 16,3 ms | 17,1 ms | 24,6 ms |
| demo, potok pomalu | 150 | 16,5 ms | 17,5 ms | 24,7 ms |
| demo, potok rychle | 20 | 16,2 ms | 17,0 ms | 17,1 ms |
| demo, pole pomalu | 150 | 16,5 ms | 17,4 ms | 17,9 ms |
| demo, pole rychle | 20 | 16,2 ms | 16,9 ms | 17,3 ms |
| velký svět, jezero pomalu | 150 | 33,7 ms | 37,1 ms | 41,2 ms |
| velký svět, jezero rychle | 20 | 32,9 ms | 36,4 ms | 37,2 ms |
| velký svět, potok pomalu | 150 | 35,3 ms | 40,8 ms | 41,7 ms |
| velký svět, potok rychle | 20 | 32,4 ms | 36,9 ms | 38,4 ms |
| velký svět, pole pomalu | 150 | 36,5 ms | 45,6 ms | 46,5 ms |
| velký svět, pole rychle | 20 | 34,4 ms | 43,7 ms | 44,7 ms |

Pomalý i rychlý zoom nad jezerem velkého světa drží P95 pod 40 ms (25 FPS). Potok je na 40,8 ms a pole 43,7–45,6 ms; to jsou ale umělé celé průlety od 15 do 150 jednotek přes hustou část světa, ne běžné hraní, a oprava sama žádné draw calls ani geometrii nepřidává – jde o stávající cenu tamního obrazu, ne o vodu. Demo svět je s velkou rezervou (P95 16,9–17,5 ms).

## Otevřené body

- **Moto G73:** oprava na telefonu změřená není (nebyl připojený). Ověřit stejný profil, hlavně PowerVR a přepnutí rozlišení 1,25 ↔ 1,5.
- **Aliasing polí:** zůstává jemný pohyb brázd a řádků na dálku; jde o samostatný výtvarný experiment, hloubková část je opravená.
- **P99 a maximum** snímků se opravou nemění; jde o stabilitu obrazu, ne o diagnostiku záseků.
