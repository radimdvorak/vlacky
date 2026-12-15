# Etapa IV-E1 – astronomický model a data pro dalekohled (pracovní záznam)

Pracovní agent: Muse Ember 1.1 Max. Větev `relay/jsi-pracovn-agent-projektu-vl-ky-godot-4-26`
nad `origin/experiment/astronomical-sky-iv` (`bd471b0`). Rozsah: pouze model,
data a testy; renderer a UI dalekohledu jsou následující úkol (IV-E2).
Needitovány: `scripts/view3d/*`, `main.gd`, `toolbar.gd`, `sky_settings_panel.gd`,
`graphics_settings.gd`, `tests/view_test.gd`, CHANGELOG/PLAN/README/hrani/
ARCHITECTURE/`work/astronomical-sky.md`. `planets.gd` beze změny chování
(nové soubory ho jen volají přes veřejné `planet_state`).

Commity: model `19b0f70`, textury `ce5f231`, katalog hvězd `3b0ea73`,
tento záznam navazuje jako čtvrtý commit.

## 1. Model (`scripts/astronomy/`, RefCounted, headless testovatelný)

### `jupiter_moons.gd` – Galileovy měsíce (Io, Europa, Ganymed, Callisto)

- GDScript port `JupiterMoons` z Astronomy Engine (cosinekitty/astronomy,
  revize `865d3da7d8112bbc7911238052c6af4aaf877181`, MIT, Don Cross):
  harmonické řady IMCCE analytické teorie L1 (rodina E5; Duriez, Lainey,
  Vienne), převod elementů ELEM2PV a pevná rotace JUP→EQJ. Atribuce a plné
  znění MIT: hlavička souboru + `scripts/astronomy/THIRD_PARTY.md`.
  Pozor na konvenci: upstream `RotateState` násobí sloupce matice
  (v kódu okomentováno); argument řad je `t = JD_TT − 2433282.5` (dny od
  1950-01-01 TT; upstream `time.tt` počítá dny od J2000.0).
- Světelný čas: iterace na topocentrickém rozsahu systému Jupiter–pozorovatel
  (3 průchody); měsíce se vyhodnocují v okamžiku emise `jd_tt_emitted`.
  Jovicentrické polohy jsou v rovníkové soustavě J2000 (EQJ), z nich
  topocentrické směry pozorovatele (paralaxa přesně vektorově), rovina
  data přes `SkyMath.precession_matrix_j2000_to_date`.

### `planet_disc.gd` – kotouče, poziční úhly, Saturnovy prstence

Samostatný soubor (zdůvodnění v hlavičce): `planets.gd` je testovaný kontrakt
Etapy III pro polohy/magnitudy všech 7 planet; geometrie kotoučů je
telescope-only příplatek pro 5 jasných planet a spotřebovává veřejné
`planet_state` jako jediný zdroj efemeridy.
- Poloměry (rovníkové/polární, km): Merkur 2439,7, Venuše 6051,8, Mars
  3396,19/3376,20, Jupiter 71492/66854, Saturn 60268/54364 (IAU WGCCRE dle
  generického PCK NAIF `pck00010.tpc`).
- Póly J2000 s lineárními drifty (°/století TT): Merkur RA 281,0097 (−0,0328)
  Dec 61,4143 (−0,0049); Venuše 272,76/67,16 bez driftu; Mars 317,68143
  (−0,1061) / 52,88650 (−0,0609); Jupiter 268,056595 (−0,006499) /
  64,495303 (+0,002413); Saturn 40,589 (−0,036) / 83,537 (−0,004).
  Ověřeno proti `N.Pole-RA/DC` (Horizons quantity 32) v referencích.
- Úhlový průměr z topocentrického rozsahu (řešen kvadraticky z geocentrické
  vzdálenosti a směru z `planet_state`, takže je konzistentní s Horizons
  `Ang-diam` – rovníkový průměr).
- PA jasného okraje χ stejnou tečnou konstrukcí jako Měsíc v `sun_moon.gd`
  (od nebeského severu data přes východ, [0, 360)).
- PA osy z promítnutého pólu J2000→data; Saturn B = planetocentrická
  šířka pozorovatele `asin(pól · (−směr))` (+ = severní strana prstenců
  k Zemi). Vnější poloměr prstenců 136 775 km (vnější okraj A prstence),
  poměr 2,2693 k rovníkovému poloměru.

## 2. API pro renderer (IV-E2) – signatury a jednotky

Vstupy všude: `jd_utc` (UTC JD float), `lat_deg`, `lon_deg` (východ kladný).

- `JupiterMoons.jupiter_moons(jd_utc, lat_deg, lon_deg, jupiter_data = {}) -> Dictionary`
  Klíče: `jd_tt`, `jd_tt_emitted`, `light_time_days`, `jupiter_ra_deg/dec_deg`
  a `jupiter_dir_date` (topocentrické, soustava data), `jupiter_distance_au`
  (topocentrický rozsah), `jupiter_angular_radius_deg` (rovníkový),
  `moons[4]` v pořadí Io, Europa, Ganymed, Callisto: `id` =
  `jupiter_moon:<klíč>`, `body_key`, `kind="jupiter_moon"`, `horizons_id`
  (`"501"`–`"504"`), `ra_deg/dec_deg` (data, topocentrické),
  `ra_j2000_deg/dec_j2000_deg`, `alt_deg`, `az_deg`, `dir` (světový jednotkový),
  `eq_dir_date`, `offset_east_arcsec` (ΔRA·cos Dec_jup od Jupiteru),
  `offset_north_arcsec` (ΔDec), `separation_arcsec/deg`, `distance_au`
  (topocentrický rozsah), `jovicentric_distance_au`, `in_front_of_disc`
  (přechod: blíže a uvnitř rovníkového poloměru Jupiteru), `behind_disc`
  (zákryt), `jd_tt_emitted`. Volitelný `jupiter_data` =
  `Planets.planet_state("jupiter", …)` ze stejného okamžiku/místa (jinak se
  dopočte; výsledek shodný).
- `JupiterMoons.jovicentric_position_au(moon_key, jd_tt) -> Vector3` (AU, EQJ;
  neznámý klíč → `Vector3.ZERO`).
- `PlanetDisc.disc_state(body_key, jd_utc, lat_deg, lon_deg, planet_data = {}, sun_data = {}) -> Dictionary`
  Pro `mercury|venus|mars|jupiter|saturn` (jinak `{}`): `range_au/range_km`
  (topocentrické), `equatorial_radius_km`, `polar_radius_km`,
  `angular_diameter_deg` (rovníkový) + `_polar_deg` + `_arcsec`,
  `illuminated_fraction`, `phase_angle_deg`, `bright_limb_pa_deg` (alias
  `chi_deg`), `axis_pa_deg` (alias `pole_pa_deg`), `pole_ra_deg/dec_deg`
  (J2000 v epoše), `pole_dir_j2000`, `pole_dir_date`, `eq_dir_date`.
  Saturn navíc: `ring_opening_deg` (B, znaménkový),
  `sub_observer_planetocentric_lat_deg` (totéž), `ring_axis_pa_deg`,
  `ring_outer_radius_km` (136775), `ring_outer_ratio`,
  `ring_outer_angular_diameter_deg`.
- `PlanetDisc.pole_direction_j2000(body_key, jd_tt) -> Vector3`.
- `StarCatalog` druhá instance pro dalekohled: `load_catalog(StarCatalog.FAINT_PATH)`
  (líně, až při prvním otevření dalekohledu) a
  `stars_in_cone(center_dir_j2000: Vector3, radius_deg: float, max_mag: float) -> PackedInt32Array`
  (indexy v pořadí katalogu = mag vzestupně; mřížka RA/Dec 5°, přesný
  dot-test). Pro pole do 8 mag volat na obou katalozích a sloučit.
- Textury: `res://data/astronomy/telescope/{mercury,venus,mars,jupiter,saturn,moon}.png`,
  `saturn_ring.png` (radiální pás RGBA, u = poloměr; landmarky v manifestu).

## 3. Licence a primární zdroje (ověřeno 2026-12-14)

- **Solar System Scope (INOVE)** – stránka textur
  https://www.solarsystemscope.com/textures/ nese u všech souborů odkaz
  CC BY 4.0 s textem „Distributed under Attribution 4.0 International
  license: You may use, adapt, and share these textures for any purpose,
  even commercially.“ (odkaz https://creativecommons.org/licenses/by/4.0/).
  Konkrétní soubory: `2k_mercury.jpg`, `2k_venus_atmosphere.jpg`,
  `2k_mars.jpg`, `2k_jupiter.jpg`, `2k_saturn.jpg`,
  `2k_saturn_ring_alpha.png` (pevné URL v buildu i manifestu, SHA-256
  vstupů i výstupů). Atribuce + poznámka o úpravách (jen Lanczos downscale
  a překódování do PNG) v `data/astronomy/THIRD_PARTY_NOTICES.txt` a
  `scripts/astronomy/THIRD_PARTY.md`.
- **NASA SVS 4720 CGI Moon Kit** – `lroc_color_poles_2k.tif` (2048×1024,
  sesterský soubor k dosavadní `lroc_color_poles_1k.jpg`), práce vlády USA,
  public domain; stránka SVS 4720 žádá kredit „NASA's Scientific
  Visualization Studio“. V `THIRD_PARTY_NOTICES.txt` jako samostatná položka.
- **Astronomy Engine** (JupiterMoons) – MIT, revize `865d3da…` (viz §1).
- **HYG v4.1** – CC BY-SA 4.0 pouze pro datové soubory (stejný scope jako
  Etapa I; `HYG_FAINT_MANIFEST.json` nese vlastní `binary_file` v licenci).
- **IAU WGCCRE póly/poloměry** – hodnoty generického PCK NAIF
  (`pck00010.tpc`, trek.nasa.gov), tj. modely IAU 2009; Horizons pro
  sub-latitude/NP.ang používá tytéž (manuál kvality 14/17).

## 4. Přesnost proti JPL Horizons (DE441) – naměřeno v sadě `view`

Reference: `tools/astronomy/fetch_planet_references.py --telescope` →
`tools/astronomy/telescope_references.json` (8 okamžiků vč. průchodu
prstenců 2025-03-23 a jedné jižní šířky; Jupiter+měsíce 501–504,
Saturn 1/2/13/14/17/20/32, Jupiter/Mars 17/32, Venuše/Merkur/Mars 10/13).
Testy v `tests/planet_checks.gd` (telescope sekce), tolerance dle zadání.
Maximální chyby za všech 8 okamžiků (výstup testu):

| Veličina | Tolerance | Naměřené maximum |
|---|---|---|
| Offset měsíce od Jupiteru (tečná rovina) | 0,01° (36″) | **0,18″** (32 hodnot) |
| Saturn B (planetocentrické, odvozené z Q32+Q1) | 0,2° | **0,0015°** |
| Saturn PA osy vs NP.ang (Q17) | 0,2° | **0,0028°** |
| Jupiter PA osy vs NP.ang | 0,5° | **0,0035°** |
| \|B\| při průchodu 2025-03-23 12:00 UTC | ≤ 0,1° | model +0,015° (Horizons planetod. sub-lat +0,017°) |
| Venuše osvětlený zlomek vs Illu% (Q10) | 0,01 | **0,00007** |
| Venuše úhlový průměr vs Ang-diam (Q13) | 2 % | **0,0032 %** (všechny kotouče ≤ 0,035 %) |

Toleranci 0,01° pro měsíce drží teorie L1 s rezervou ×200; skutečný limit
je přesnost středu Jupiteru z `planets.gd` (VSOP87), která se do offsetů
promítá jen nepatrně (shodné světelné časy se v offsetu ruší).
Pozn.: Horizons Q14 `ObsSub-LAT` je planetodetická šířka – u Saturnu se od
planetocentrického B liší až o ~5° (zploštění 0,098); test proto B porovnává
s planetocentrickou hodnotou odvozenou v fetcheru z Q32 pólu a Q1 směru
(a planetodetickou kontroluje jen u průchodu, kde obě splývají k 0).
Čas: měsíce + 5 kotoučů medián ~1,0 ms (debug headless; strop testu 5 ms).

## 5. Velikosti

Textury (`tools/astronomy/build_telescope_assets.py`, zdroje jen ve
`%TEMP%\vlacky-ive1-src`): repo PNG celkem **5 662 574 B**; teoretický
ETC2+mipy **2 927 284 B** (Merkur 87 382; každá 1024×512 planeta 349 526;
prstence 1024×64 ~43 700; Měsíc 2048×1024 1 398 102), BPTC+mipy dvojnásobek.
Skutečné importované `.ctex` (VRAM komprese + mipy, jako `milky_way.png`):
planeta 349 596 B, Merkur 87 452 B, prstence 87 620 B (S3TC varianta
v PCK), Měsíc 1 398 172 B – tedy v APK ≈ součet ETC2 variant (~2,9 MB)
+ 7× `.import` deskriptor (~250 B) + manifest 7 608 B. Vše se načítá až
v dalekohledu (další úkol), běžná hra textury nereziduje.

Doplňkový katalog (16 B/hvězda + 16 B hlavička, po dedupu buildu):

| Limit | Hvězd 6 < mag ≤ limit | Binární velikost (16 + 16 × počet) |
|---|---|---|
| 7,5 | 20 721 | 331 552 B |
| **8,0 (zvoleno)** | **36 415** | **582 656 B** |
| 8,5 | 56 746 | 907 952 B |

Počty 7,5 a 8,5 jsou ze skenu CSV před dedupem buildu (build pro zvolených
8,0 odečetl 2 duplicitní řádky, proto 36 415 místo 36 417 ze skenu);
u limitů 7,5/8,5 je tedy nejistota ±2 hvězdy.

Volba 8,0 dle návrhu vedoucího: nad 7,5 přibývá ~15,7 tisíce hvězd
celoplošně (pro pole dalekohledu ~1–2° řádově jednotky navíc ve světě
slabých hvězd), nad 8,0 dalších ~20,3 tisíce už jen za cenu ~+325 kB
a Plejády rostou z 24 na 25 hvězd v 1° – malý přínos. Test Plejád (`tests/astronomy_checks.gd`):
v 1° kolem M45 (RA 56,85°, Dec +24,117° J2000) katalog ≤6 dává 11 hvězd,
doplněk 13, celkem **24** – shodné s přepočtem z HYG CSV; mřížkový kužel
ověřen proti brute-force skenu (M45, pól, přechod RA, limity mag).

Exportní kontrola (jako IV-data §7): `--export-pack Windows` do TEMP,
adresář PCK parsován v Pythonu (991 položek, konec přesně na EOF,
0 duplicitních cest): pro `telescope/*.png` jen 7 deskriptorů
`*.png.import` (celkem ~1,8 kB) a importovaná `.ctex` pod
`.godot/imported/` – **0 surových PNG**; `TELESCOPE_MANIFEST.json`
7 608 B a aktualizované `THIRD_PARTY_NOTICES.txt` (6 302 B) jednou.
Do `include_filter` všech tří presetů přidány
`data/astronomy/telescope/*.png` a `*.json` (glob `*.png` v kořenu
adresáře by podadresář nepokryl).

## 6. Testy a ověření

- `Godot --headless --path . --import` po každém kroku; `.uid`/`.import`
  v commitech.
- Cílená sada `view` (`tests/run.ps1 -Suite view -Jobs 1`):
  **10 442 kontrol, 1 selhání** – výhradně předexistující kontrola
  `view_test.gd:1185` „Layer received set_highlighted…“ v Sky Exploreru.
  Na čisté bázi `bd471b0` (dočasný worktree) tatáž sada: 10 206 kontrol,
  **stejné 1 selhání** – nejde o regresi IV-E1; oblast je v paralelním
  review (mimo můj editovatelný rozsah). Přírůstek mých kontrol: +236
  (telescope v `planet_checks.gd` + faint/kužel v `astronomy_checks.gd`).
  `results.json` běhu: `%TEMP%\vlacky-tests-5e9e2c056416492aa71bb2894ae7f227\`.
  `Full` neběžel: neměním sdílené pomocníky ani chování `planets.gd`
  (jen přidané metody v `star_catalog.gd` + nové soubory); dopad kryje
  sada `view`, která planetární i astronomické kontroly obsahuje.
- Replay hlavního katalogu po rozšíření buildu: `hyg_stars.bin` SHA-256
  shodný s `MANIFEST.json` (`b8cc4691…`); vstupní HYG SHA shodný
  (`d9f69fd8…`). Faint bin `c4141789…`, 582 656 B.

## 7. Otevřená rizika a předání rendereru (IV-E2)

1. **Radiální kalibrace pásu prstenců:** SSS absolutní posun poloměru
   nedokumentuje. Landmarky zdroje: alfa začíná u≈0,0527, Cassiniho
   dělení u≈0,6987 (měřeno v buildu). Doporučený start: u_start_alfa ↔
   1,239 R_eq (vnitřní okraj C), u=1 ↔ 2,269 R_eq (136 775 km) → Cassini
   na ~1,94 R_eq (pravých 1,95). Renderer má kalibraci vizuálně ověřit.
2. **Fáze natočení textur:** mapy se dodávají tak, jak je SSS/SVS dávají
   (stejná centrace primárního poledníku). Absolutní natočení vůči
   `axis_pa_deg`/pólu (např. Sys III u Jupiteru vyžaduje W z WGCCRE, který
   sem vědomě nedodávám) je úkol rendereru; model dává póly a PA, ne W.
3. **Příznak zákrytu** v `jupiter_moons.gd` používá rovníkový poloměr
   Jupiteru (bez zploštění 0,065) – u limbových přechodů může příznak
   kolísat na hranici; pro renderer stačí jako hrubý stav.
4. **Předexistující vada buildu katalogu:** `build_star_catalog.py` při
   hlavním buildu přepisuje `ATTRIBUTION.txt` čistým HYG textem a smaže
   ručně připojené sekce dalších etap (např. Milky Way SVS 4851).
   Pro faint build jsem přepsání omezil na hlavní katalog
   (`--binary-name hyg_stars.bin`), hlavní chování zůstává – k opravě
   vedoucím (např. generovat jen HYG část / skládat sekce).
5. **Sada `view` má na bázi 1 selhání** (viz §6) – integrace IV-E1 do
   `experiment/astronomical-sky-iv` ji zdědí; opravu řeší paralelní
   review Sky Exploreru, ne tato větev.
6. **Póly:** použity modely IAU 2009 (PCK00010), stejné jako Horizons;
   WGCCRE 2015 hodnoty pro Jupiter/Saturn drifty nemění (ověřeno
   v referencích na ≤0,003° v PA). Rozsah přesnosti modelu 1900–2100
   jako u `planets.gd`; reference pokrývají 2025–2027.
7. Textury planet jsou 1024×512 (Merkur 512) – při velkém přiblížení
   v dalekohledu budou měkké; vyšší rozlišení (8k zdroje SSS existují)
   je rozhodnutí rendereru podle měření na A7. Měsíc 2048 je nativní
   rozlišení zdroje 2k.

## 8. IV-E2 renderer a ovládání dalekohledu (hotovo)

Nový `scripts/view3d/sky_telescope.gd` (vlastní ho `SkyExplorer`,
vzniká lazy při prvním otevření – žádný uzel/textura/katalog předtím)
+ shadery `telescope_planet.gdshader`/`telescope_ring.gdshader` +
rozšíření `AstronomicalSky` (konstantní pixelové hvězdy, lazy 2K
Měsíc, suprese Slunce) a `starfield.gdshader` (pixel_mode).

Ovládání: ikona dalekohledu je pátý slot sloupce vpravo. S výběrem
dalekohled míří a živě sleduje objekt podle `id` (i pod horizont –
sledování se zastaví na horizontu, azimut dál); bez výběru míří do
středu pohledu. Tah = jemné rozhlížení (pouze bez zámku), pinch/
kolečko = skutečné pole 3,0°→0,4° přes průměr okuláru (kamera má
min FOV 1°, takže se okulár při hlubokém zoomu zmenšuje, aby pole
0,4° zůstalo přesné). Ťuk v okuláru vybírá a zámkuije objekt
(vč. slabých hvězd z kužele); ťuk na planetu otevírá detail.
Šipka zpět v levém horním rohu, Esc i Android Zpět vracejí do
pozorování ve stejném směru (předchozí FOV exploreru se obnoví).

Skutečný pohled: Měsíc se stávajícím shaderem/fází, jen s lazy 2K
texturou (po zavření se uvolní a vrátí 512); planety jako kotouče
se skutečným úhlovým průměrem, texturou, fází a orientací pólů
(`planet_disc` + shader dle §7.2 – subpozorovatelský střed, Sys III
absolutní W se záměrně nedoplňuje); prstence s kalibrací §7.1
(u=0 ↔ 1,239 R_eq, u=1 ↔ 2,269 R_eq) jako dvě poloviny se správným
pořadím kreslení kolem kotouče; Galileovy měsíce jako body na
skutečných offsetech (velikost min. ~6 px, jinak by zmizely);
hvězdy do mag 8 lazy kuželem (přestavba jen při posunu >0,4°,
změně zoomu >25 % nebo vynuceně, throttle 200 ms). Hvězdy mají
ve všech pohledech konstantní velikost v pixelech: hlavní pole
přepíná `pixel_mode` (shader přes uniform `pixel_focal`
počítaný z VFOV v GDScriptu – `PROJECTION_MATRIX[1][1]` se
v SubViewportu ukázala nespolehlivá a hvězdy při FOV ~1° zaplavily
pole bílou; standard přestavuje mřížku s px velikostmi, throttle
stejný jako rebuildy), slabé hvězdy kužele se kreslí rovnou
v px velikostech měkkou tečkovou texturou (bez ní šly vidět jako
tvrdé čtverce) s dalekohledovou strmější jasnostní/velikostní
křivkou podle magnitudy (mag 2,9 ~1,7× jasu a ~2,6× velikosti
oproti mag 8) a minimální velikostí ~3 px; jasní členové Plejád
tak čtou jako kulaté modrobílé body znatelně nad slabým
pozadím. Maska vně okuláru je plně neprůhledná. Po dobu otevřeného dalekohledu
jsou potlačeny stylizované planetní body (jejich záře by při
malém poli zaplavila obraz), čáry souhvězdí (úhlová šířka →
plný pruh přes okulár), ilustrace souhvězdí a pás Mléčné dráhy;
efemeridy/deskriptory běží dál živě. 3D uzly dalekohledu žijí
v SubViewport světě (`_vm.view`) – v hlavním stromě je kreslí
hlavní kamera a v okuláru nejsou vidět (nalezeno bisectem).

Detail (jen planety, viditelně stylizovaný): vstup pinch za limit
skutečného pohledu (nejbližší jasná planeta středu) nebo ťukem na
planetu v okuláru; kotouč přes ~55 % okuláru (pinch 30–80 %),
textura/fáze/prstence, u Jupiteru měsíce ve stejném měřítku
(pokud se vejdou), orientace přes paralaktický úhel (test ±2°
proti nezávislému přepočtu). Odlišení: teplý jantarový rámeček +
symbol lupy – nikdy nemůže splést se skutečnou optikou. Malý
oranžový kroužek uvnitř rámečku vpravo nahoře je právě ta lupa
(záměrný marker stylizovaného detailu, kreslený celý uvnitř
okuláru). Ťuk mimo
kotouč, šipka zpět nebo Esc se vrací do skutečného pohledu.

Slunce: střed okuláru do 8° od viditelného Slunce zavře clonu
(velký jednoduchý symbol bez textu) a s hlasem přehraje jednou
`safety.sun`; kotouč Slunce se v dalekohledu nikdy nekreslí
(`sun_suppressed`, testováno vizuálně i stavem uzlu).

Okulár (Control `_draw`, bez vlastního shaderu – funguje i ve
fallbacku): A tenký světlý prstenec + měkká vinětace (výchozí),
B kovový rámeček, C hvězdicová záměrná osa. Varianty se liší
proměnnou `eyepiece_variant`; srovnání v renderech.

Výkon/fallback: `standard` kreslí texturované sféry bez měkkého
terminátoru (fáze jen u Měsíce stávajícím baked postupem), jinak
funkčně stejné (prstence, měsíce body, slabé hvězdy, blokace).
Měření na PC (capture `tools/asky_telescope_capture.gd`, tablet
2000×1200): první (studené) otevření ~50 ms, draw cally skutečný
pohled 116 a detail 117 (`metadata.json` v iv-e). Měsíc má
v dalekohledu skutečnou úhlovou velikost (multiplikátor ruší
stylový škálovací faktor A/B/C až 4,375×) a 2K povrch se
ztlumeným ziskem (`texture_gain` 0,72), aby se nepřepálil.
Běžná hra/pozorování bez dalekohledu dalekohledem neplatí
(nulové uzly do prvního otevření; po zavření se velké textury
uvolňují, katalog slabých hvězd zůstává načtený ~0,6 MB).

Testy (`view`, nová sekce `_telescope_checks`): lazy vznik,
vstup slotem, zámek a sledování posunem JD, zoom limit → detail,
orientace detailu ±2°, strany Galileových měsíců, rovina
Saturnových prstenců, identita planety v detailu, 2K textura
Měsíce a její vrácení, konstantní px hvězd (standard mřížka +
shader uniform), blokace Slunce, zastavení na horizontu,
uvolnění textur po zavření, klasická obloha = konec obojího.
Výsledek: view PASS (10505 kontrol), Full PASS (16464
kontrol, 14 suit). Rendery iv-e/tablet
(16 snímků vč. variant okuláru, srovnání pohledů a sekvence
přiblížení) v `%TEMP%\vlacky-asky4-renders\iv-e\tablet\`.


## 9. Kolo oprav po review IV-E2 (Gemini 4 Neon High)

Pracovní agent Claude Opus 5.5 (Claude Code), větev
`relay/opravit-n-lezy-review-dalekohledu-etapy` nad
`experiment/astronomical-sky-iv` `2fc2add`. Každý nález byl nejdřív
ověřen (render „před“ v `%TEMP%\vlacky-asky4-renders\iv-e-before\tablet\`
ukázal Velkou rudou skvrnu nahoře, oříznuté prstence a detail Saturnu
v polovičním kruhu). Všechny nálezy platily, žádný nebyl zamítnut.

| Nález | Stav | Oprava |
|---|---|---|
| P1.1 planety vzhůru nohama, NaN u pólu | opraveno | `disc_xy.y = 1 − 2·UV.y` jako `moon_disc`; východ z `cross(pól, k pozorovateli)` s náhradou před `normalize`, délka od poledníku v rovině rovníku |
| P1.2 `standard` = čtverce | opraveno | `SphereMesh` (64×32) s osou Y na pól a −Z k subpozorovatelskému poledníku, neprůhledná, hloubka; shadery jen líně `load()` v shader cestě |
| P1.3 Slunce | opraveno | `AstronomicalSky.set_sun_suppressed()` skryje disk okamžitě (i styl Měsíce A), příznak je i v `need_bodies`; blokace každý snímek v `prepare_aim`; práh −2° (`sun_fade`), `SkyTelescope.sun_blocks_aim()` |
| P1.4 prstence, okulár v detailu | opraveno | rozměr detailu ze skutečné FOV a kruhu okuláru; Saturn: vnější okraj `min(1,5·detail_frac, 0,85)`; detail vždy plný kruh; `open()` vrací pole 1,5° a `detail_frac`; `vfov_for_field(field)` používá parametr |
| P1.5 Galileovy měsíce v detailu | opraveno | gnómonická projekce `moon − Jupiter` do os kamery, měřítko poloměrem kotouče; `behind_disc` skryté v detailu i v reálném pohledu; test porovnává obrazovkový směr detailu se skutečnou projekcí (4 měsíce, odchylka 0,0°) |
| P1.6 Zpět | opraveno | `SkyExplorer.handle_go_back()` (detail → skutečný pohled → pozorování → krajina) pro Android Zpět, Esc i obě šipky; `quit_on_go_back` beze změny logiky, `auto_accept_quit` nedotčen |
| P2.7 dotyky | opraveno | `SkyTelescope.cancel_pointer()` volané z exploreru; zrušené uvolnění (`canceled`) bez akce; ťuk mimo kruh okuláru v reálném pohledu nic nevybere |
| P2.8 slabé hvězdy | opraveno | mesh v J2000 na poloměru 0,99 R (Měsíc 0,98 R), sféra se otáčí každý snímek; jen nad horizontem s extinkcí, limit `_star_mag_limit + 2` (max. 8), jas `_visibility · _star_weather_att`. Zdvojení jasného katalogu platilo: v reálném pohledu se teď skrývá hvězdné pole oblohy (`stars_suppressed`) a kužel kreslí každou hvězdu jednou (deduplikace přes limit by zmenšila jasné členy Plejád, viz render) |
| P2.9 výkon | opraveno | sdílená efemerida (`all_planets` + 1× Slunce + `disc_state` s daty + `JupiterMoons` s `jupiter_data`), znovupoužití do 30 s JD, směry otáčené každý snímek; sledování planet a slabých hvězd bez `visible_sky_objects`, ostatní cíle throttle 200 ms; výběr `star:faint:*` v exploreru přežije `refresh_selection_dir`; maska + viněta jako jeden cachovaný `canvas_item_add_triangle_array` s plynulým gradientem; jedna textura prstenců |
| P2.10 zpoždění, pixel mode | opraveno | umístění každý snímek z `basis_of(az, el)` (detail v lokálu kamery, uniformy ze světové báze); přepnutí `star_pixel_mode` je v `standard` tvrdý rebuild |
| P2.11 renderer, úklid | opraveno | `_check_renderer()` / `open()` přestaví uzly při změně `renderer_kind`; `_exit_tree()` uvolní rig pod kamerou |
| P3 mipmapy | opraveno | `textureLod(…, 0)` + `filter_linear`, `standard` bez mipmap |
| P3 C-prstenec | opraveno | `alpha_first_u` 0,0527 ↔ 1,239 R_eq, u=1 ↔ 2,2693 R_eq (vnitřní okraj meshe 1,182) |
| P3 citlivost | opraveno | jemný posun = pole / průměr okuláru (stejný pocit při 3° i 0,4°) |
| P3 symbol Slunce | opraveno | zavřená lamelová clona + tlumené sluníčko v červeném zákazovém kruhu, bez textu |

Upřesnění k §8: Zpět už nevrací z detailu rovnou do pozorování; `standard`
dřív kreslil čtverce (ne sféry); slabé hvězdy už nejsou před Měsícem.

**Měření (PC, capture 2000×1200, `metadata.json`):** první (studené)
otevření před 31 ms / po 40 ms (šum 29–40 ms mezi běhy, beze změny
trendu); draw cally reálný pohled 116 → 22, detail Jupiteru 117 → 24,
`standard` detail Jupiteru 24, Saturnu 23. Úspora je hlavně maska okuláru
(64 polygonů + 10 oblouků vinětace → 1 volání).

**Testy:** `view` PASS 10 548 kontrol (nové kontroly v `_telescope_checks`:
Slunce i se stylem A bez snapu a pásmo −2..0°, strana měsíců proti
skutečné projekci, Zpět po úrovních přes notifikaci/Esc/šipku, vešlé
prstence při výchozím i max. pinch, reset pole, skutečná obnova
`planet_layer`/`milky_way_layer`/`constellation_layer` a hvězdného pole,
`standard` koule + přepnutí zpět, okamžitý pixel mode ve `standard`,
sdílená efemerida, `cancel_pointer` a zrušená uvolnění, ťuk mimo okulár,
Plejády s neprázdným kuželem, poloměr mezi Měsícem a sférou);
`Full` PASS 16 507 kontrol / 14 sad.

**Rendery:** `%TEMP%\vlacky-asky4-renders\iv-e\tablet\` (18 snímků vč.
`standard_jupiter_detail` a `standard_saturn_detail`, `metadata.json`
s revizí, polohou, kamerou a měřeními).

**Otevřená rizika:**
- Nic neověřeno na Galaxy Tab A7 ani Moto G73 (výkon P95, PowerVR
  `standard` koule, dotyk); čísla jsou z PC.
- `standard` dál nemá fázi (Venuše a Merkur jako plný kotouč).
- Galileovy měsíce v detailu jsou ve skutečném měřítku vůči kotouči, takže
  vzdálenější měsíce bývají mimo kruh (v reálném pohledu jsou vidět).
- Planetní kotouče leží před Měsícem (zákryt planety Měsícem se nekreslí);
  předexistující, mimo rozsah.
- Explorer sám dál volá `visible_sky_objects(true, 3)` každých 200 ms při
  výběru (mimo dalekohled, předexistující); přestavba kužele slabých hvězd
  (~1× za 60 s a při posunu 0,4°) na A7 nezměřena.
- Kalibrace prstenců zůstává vizuální odhad (Cassini ~1,94 R_eq).

### 9.1 Kolo 2 (review Neon High: schváleno po 2× P2 + 1× P3)

Nad `310e836`. Všechny tři nálezy ověřeny jako platné (vznikly skrytím
hvězdného pole v reálném pohledu, kdy kužel dalekohledu nese i jasné hvězdy):

- **P2-a nízký limit:** `_maybe_rebuild_faint` zahazoval celý kužel při
  `_star_mag_limit + 2 ≤ 3` (soumrak, déšť, mlha), takže zmizel i Sirius.
  Kužel teď ruší jen `_visibility ≤ 0,002`; limit dál ořezává jednotlivé
  hvězdy. Test: při limitu 0,5 mag je nejjasnější hvězda z exploreru
  i v dalekohledu.
- **P2-b rychlý tah:** `prepare_aim()` (mimo detail) přestaví kužel ve
  stejném snímku, když míření uteče z rezervy
  `0,30 · pole + 0,60°` (`faint_cone_outrun()`), bez čekání na 200ms
  throttle. Test: posun 0,5° v throttle čeká, posun za rezervu se
  přestaví v témže snímku.
- **P3:** `enter_detail()` volá `_update_sun_block()` hned po
  `_track_target(0.0)`.

Ověření: `view` PASS 10 552 kontrol
(`%TEMP%\vlacky-tests-497cdc58e5014eb2a3b04dc947fb87d8\results.json`);
`Full` nespuštěn (změny jen v `sky_telescope.gd` a testech). Kontrolní
render `%TEMP%\vlacky-asky4-renders\iv-e-round2\pleiades_real.png` shodný
s kolem 1. Otevřená rizika beze změny (§9).

### 9.2 Planeta zapadá během otevřeného detailu (externí review)

Potvrzeno deterministickým testem před opravou: detail se schovával
jen při prázdné efemeridě (`_place_detail`), sledování pod horizontem
jen zastavovalo výšku na 0, takže zvětšená planeta zůstávala kreslená
v kamerovém prostoru i po západu (shader i `standard`).

Oprava (`scripts/view3d/sky_telescope.gd`, `_place_detail`): vektor
planety pod horizontem (`dir.y < 0`) volá `exit_detail()` – přirozený
návrat do skutečného pohledu dalekohledu stejně jako Zpět z detailu;
dalekohled i pozorování zůstávají otevřené, míření dál drží horizont
sledováním. Kontrola běží při každém umístění detailu (každý snímek
přes `prepare_aim` i při refresh z pinch/ťuku).

Regrese v `tests/view_test.gd` (`_telescope_checks`, oba renderery):
Saturn 2025‑01‑16 20:00 (výška ~+7°) otevře detail, sky time se
posune na 21:30 (~−7°) stejnou cestou jako ve hře (`set_custom_datetime`
+ `_refresh_day_light` + `sky.refresh`); kontrola čeká `not detail_active`,
telescope i explorer aktivní a skrytý `_detail_root`. Scény Saturnu
v téže funkci (prstence shader i `standard`), které detail otevíraly
ve 21:00 už pod horizontem, nově běží ve 20:00.

Ověření: `view` PASS 10 589 kontrol
(`%TEMP%\vlacky-tests-85e03c5c02a94c27900c9f21eeb213ba\results.json`);
před opravou selhávaly jen 4 nové kontroly západu.
