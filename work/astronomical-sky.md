# Astronomical Sky – Koncepce a dlouhodobý plán

Skutečná, výtvarně stylizovaná noční obloha pro Vláčky založená na reálných astronomických datech a výpočtech. Cíl není profesionální planetárium, ale přirozené, klidné a objevitelské obohacení herního světa v duchu Vláčků (bez bodů, časového tlaku a povinných úkolů), plně funkční offline a plynulé i na Samsung Galaxy Tab A7 (cíl dodatečné režie **≤ 0,5–1,0 ms/snímek**, celkový limit P95 ≤ 40 ms).

---

## 1. Analýza současného stavu (`main` `72434c1`)

| Oblast | Současný stav v kódu | Dopad na návrh Astronomical Sky |
|---|---|---|
| **2D obloha a večer** | `scripts/atmosphere.gd:1-66`: 2D mapa nemá oblohu; při `world._evening` kreslí poloprůhledný modrý závoj (`Color(0.08, 0.13, 0.25, 0.38)`) a teplé kužely lamp/světel. Při vstupu do 3D se skrývá. | Astronomická obloha patří primárně do 3D (nadhled, horizont, kabina, pohled z očí postavičky). 2D večer zůstává beze změny. |
| **3D obloha a prostředí** | `scripts/view3d/world_view.gd:120-143, 375-395, 1918-1988`: `WorldEnvironment` používá `Environment.BG_SKY` + `ProceduralSkyMaterial` (`_sky_material`). **Zásadní existující optimalizace:** `reflected_light_source = REFLECTION_SOURCE_DISABLED`, `ambient_light_source = AMBIENT_SOURCE_COLOR`, `sun.sky_mode = SKY_MODE_LIGHT_ONLY`. | Protože osvětlení scény nepoužívá sky radiance cubemapu, nesmíme ji nechtěně invalidovat. `ProceduralSkyMaterial` zůstává jen pro gradient oblohy měněný při přechodu den/noc/počasí; samotné hvězdy a budoucí tělesa mohou žít jako samostatná levná vrstva bez invalidace sky radiance. |
| **Horizont a kamera** | `world_view.gd:129-143, 1992-2058`: horizontální prstenec `_horizon_ring` sahá až 280 jednotek za `bounds` a přechází do `_horizon_color`. `view_mode.gd:642, 659-707`: kamera má v kabině `far = 250.0` a rozhled `_look_pitch` až **±80°** (hráč se z kabiny může dívat vysoko na oblohu!); v nadhledu `far = max(250, _distance * 3)`. | Hvězdná sféra musí být za veškerou 3D geometrií světa a nesmí být oříznuta `camera.far = 250`, ale přitom musí respektovat depth test (stromy, domky, mosty a střecha kabiny hvězdy zakrývají) a nad horizontem přirozeně pohasínat (extinkce u obzoru, pod horizontem 0). |
| **Orientace 3D světa** | `world_view.gd:364`: `point(p, height) = Vector3(p.x * SCALE, height, p.y * SCALE)`. Na 2D mapě je nahoru `−Y`, doprava `+X`. | Jednoznačná mapová konvence ve 3D: **Sever (N) = `−Z`**, **Východ (E) = `+X`**, **Jih (S) = `+Z`**, **Západ (W) = `−X`**, **Zenit (Up) = `+Y`**. Pravotočivý systém bez zrcadlení: při pohledu na sever je východ vpravo a hvězdy se kolem Polárky otáčejí proti směru hodinových ručiček. |
| **Den / Večer** | `world_state.gd:63`: binární `evening: bool`. `world_view.gd:1934-1971`: `dusk` nastaví fialovomodrou oblohu (`#46598c` → `#c99f9d`), nízké teplé slunce (`-22°`), lampy (`lamp_lighting.gd`), vánoční světýlka a noční kouř. | V Etapě I rozšiřujeme `evening` o plynulý přechod do stylizované noční oblohy s hvězdami, při zachování možnosti přepnout na klasickou původní večerní oblohu. Plný 24h cyklus Slunce a soumraků přijde až v Etapě II. |
| **Roční období a kalendář** | `world_state.gd:55-68`, `main.gd:3993-4069`: `season` (`spring`/`summer`/`autumn`/`winter`), `season_auto` (5/10/20 min), `season_auto_remaining`, `calendar_month` (pro prosincové Vánoce), CLI `--season-cycle-seconds=`. | Nevytváříme paralelní sezónní systém. V herním režimu astronomické datum přímo vychází ze `season` (a při `season_auto` plynule postupuje kalendářem podle `season_auto_remaining` uvnitř daného období). |
| **Počasí a mlha** | `weather.gd:4-6`, `world_view.gd:1982-1987`, `view_mode.gd:74`: `clear`, `rain`, `snow`, `fog` (`CLOUDY_KINDS` = `rain`/`snow`/`fog`). Při mlze se zapíná exponenciální `environment.fog_enabled` (`fog_sky_affect = 1.0`) a 3D viewport přechází na 85 % rozlišení (`FOG_FACTOR`). | Viditelnost hvězd přirozeně reaguje na `weather` (při dešti/sněžení/mlze silný útlum nebo skrytí, při jasnu plná viditelnost). Žádná dodatečná celoobrazovková mlha navíc. |
| **Ukládání a nastavení** | `world_store.gd` (`VERSION := 41`), `entity_state.gd`, `history_state.gd` ukládají svět; `scripts/view3d/graphics_settings.gd` ukládá uživatelské/zařízenové předvolby (`shadows_3d`, `chase_camera`, `performance_info`, `building_aids`) mimo svět. | V Etapě I ukládáme volby astronomické oblohy (`sky_mode`, `sky_time_mode`, `sky_style`, `sky_twinkle`) přes `GraphicsSettings` jako bezpečnou uživatelskou preferenci — bez změny `WorldStore.VERSION` a bez rizika pro stávající světy. V budoucích etapách (vlastní poloha/čas konkrétního světa) lze čistě přidat volitelnou migraci do `WorldStore`. |
| **Grafické profily a export** | `render_options.gd`, `device_profile.gd` (Galaxy Tab A7 = `ADRENO610`, Moto G73 = `BXM8256`, `gl_compatibility`). `export_presets.cfg:10,62,90` má explicitní `include_filter` pro ne-Godot soubory! | Runtime binární katalog (`data/astronomy/*.bin`, `data/astronomy/*.json`) **musí** být zařazen do `include_filter` ve všech exportních profilech (Android, Windows, Linux), aby byl distribuován offline uvnitř APK/PCK. |
| **UI a testy** | `toolbar.gd:941-996`, `tests/advanced_play_test.gd:1410` ověřuje přesně 3 řádky v panelu Prostředí (`_environment_rows.size() == 3`) a těsné umístění na úzkém displeji. | Přepínač klasické/astronomické oblohy lze umístit do 3. řádku („Světlo ve scéně“) bez přidání 4. řádku; experimentální ovládání pro porovnání období a nočních hodin žije jako samostatný sbalitelný proužek ve 3D pohledu (`view_mode.gd`). |

---

## 2. Průzkum astronomických datových zdrojů

Projekt Vláčky je licencován pod **MIT License** (`LICENSE`). Veškerá runtime data musí fungovat 100 % offline bez API, internetu a GPS a jejich licence musí být čistě slučitelná s MIT a redistribucí v APK/MSI/ZIP.

| Zdroj | Kvalita a přesnost | Licence a kompatibilita s MIT | Redistribuce a atribuce | Velikost dat / assetu | Kompatibilita Godot 4.7 (`gl_compatibility`) | Výpočetní náročnost & závislosti | Rozhodnutí |
|---|---|---|---|---|---|---|---|
| **Yale Bright Star Catalogue, 5th Revised Ed. (`CDS VizieR V/50`, `catalog.gz`)** | Vysoká: ~9 110 hvězd do ~6,5 mag, J2000 RA/Dec, `Vmag`, `B-V`, HR ID. | Původně předpokládané Public Domain **neobstálo při licenčním auditu**: NASA HEASARC u BSC5P upozorňuje, že práva Yale/autorů nejsou doložená. | — | Náš binární katalog (`Vmag ≤ 6.0`, ~5 000 hvězd) ~80 KB. | Plná. | Nulová za běhu. | **Zamítnuto po licenčním auditu (Etapa I, 2. kolo review).** Původní importní skript BSC5 byl nahrazen HYG importem níže; soubor `bsc5_stars.bin` odstraněn z repozitáře. |
| **HYG Database v4.1** (`astronexus/HYG-Database`, `hygdata_v41.csv`) | Velmi vysoká (119 626 hvězd do ~14 mag; sloučení Hipparcos + Yale BSC + Gliese). Souřadnice J2000; `ra` v hodinách, `dec` ve stupních, `ci` = B-V, `hr` = HR číslo. | **CC BY-SA 4.0** — jasně doložená licence v repozitáři zdroje. Pod CC BY-SA 4.0 je výslovně jen odvozený datový soubor `hyg_stars.bin`; kód hry zůstává 100 % MIT (právní vymezení v `data/astronomy/LICENSE` s úplným zněním licence). | Atribuce (David Nash / Astronomy Nexus) + ShareAlike na datový katalog. | Zdroj CSV ~34 MB; filtrovaný binární katalog (`mag ≤ 6.0`, 5 070 hvězd, 16 B/hvězda) **81 136 B**. | Plná (přes offline import). | Stejná po filtraci. | **VYBRÁNO jako primární zdroj pro Etapu I (a základ Etapy IV).** |
| **NASA Deep Star Maps 2020 (`SVS 4851`)** | Špičková fotografická/vědecká mapa (1,7 mld. hvězd z ESA Gaia DR2 + Hipparcos-2 + Tycho-2 + BSC5), equirectangular v ICRF i galaktických souřadnicích. | **Public Domain** (NASA/GSFC SVS). **Kompatibilní s MIT.** | Atribuce *NASA/GSFC Scientific Visualization Studio* + *ESA/Gaia/DPAC*. | Zdroj 4K EXR 34 MB (8K 124 MB). Komprimovaná 2K textura pro hru ~0,5–2 MB APK, 4–8 MB VRAM. | Vyžaduje správné sRGB/linear a ETC2/ASTC kompresi; v 2K/4K ale bodové hvězdy při 65° FOV aliují. | Celoobrazovkový sky shader (trig `atan`/`asin` + texture fetch na každý pixel oblohy). | **Odloženo pro Etapu III** jako zdroj pro stylizovanou, nízkofrekvenční vrstvu **Mléčné dráhy** (~150–400 KB); pro ostré hvězdy v Etapě I vyhodnoceno v prototypu B/C. |
| **Astronomy Engine** (`cosinekitty/astronomy`) | Výborná: ~1 úhlová minuta oproti USNO NOVAS / JPL (Slunce, Měsíc, planety, fáze, východy/západy, soumraky, konjunkce, zatmění). | **MIT License**. **100 % kompatibilní s MIT.** | Zachování copyright/MIT oznámení při převzetí algoritmů. | Malá knihovna (C/JS/Python; bez velkého katalogu hvězd). | Algoritmy snadno přenositelné do čistého GDScriptu. | Nízká (ephemeris Slunce/Měsíce/planet 1× za sekundu nebo za několik snímků). | **Vybráno pro vývojové ověření a jako hlavní zdroj algoritmů pro Etapy II, III a V.** |
| **Godot Astronomy** (`roboking123/godot-astronomy`) | Přímý GDScript port `cosinekitty/astronomy` (~1 arcmin). | **MIT License** (zděděno z `cosinekitty/astronomy`; před případným převzetím kódu vždy ověřit aktuální soubor `LICENSE` v repozitáři). | Dle MIT. | GDScript soubory (~stovky KB). | Navrženo pro Godot 4.6+ (kompatibilní s 4.7.2). | Čistý GDScript; pro Etapu I zbytečně obsáhlé (hvězdná sféra potřebuje jen JD + GMST/LST + precesi). | **Referenční / budoucí základ pro Etapy II–V** (preferujeme vlastní štíhlý výběr potřebných funkcí bez těžké závislosti). |
| **Stellarium** (`Stellarium/stellarium`) | Referenční planetárium, vysoká přesnost. | Kód **GPL-2.0** (nekompatibilní s MIT!). Skycultures většinou **CC BY-SA / CC BY-ND** (často i Free Art License u ilustrací). | Kód ani CC BY-SA/ND skycultures **nelze** přebírat do MIT repozitáře. | Velké (desítky MB). | N/A (C++/Qt). | N/A. | **Pouze jako nezávislá referenční aplikace při vývoji/testování**, nulový přenos kódu či dat. |
| **NASA JPL Horizons API** (`ssd-api.jpl.nasa.gov`) | Špičková referenční přesnost efemerid. | **Public Domain** (U.S. Gov, Fair Use pro API). | Citace NASA/JPL. | Online služba (nepoužívá se v runtime!). | N/A (pouze offline/vývojové dotazy). | Nulová v runtime. | **Vývojový a ověřovací zdroj** referenčních hodnot pro nezávislé testy (zejména Etapy II–V a křížová kontrola Etapy I). |

### Reprodukovatelný offline import katalogu hvězd
- **Licenční audit BSC5P vs. HYG v4.1:** Etapa I původně importovala Yale BSC5 z CDS VizieR V/50 v domnění Public Domain. Nezávislé review odhalilo, že NASA HEASARC u BSC5P výslovně upozorňuje na nedoložené vlastnictví práv Yale/autorů — právní nejistota nevhodná pro distribuční asset. Přechod na **HYG Database v4.1** (`CC BY-SA 4.0`, jednoznačná licence v repozitáři `astronexus/HYG-Database`) tuto nejistotu odstraňuje; share-alike se vztahuje pouze na odvozený datový soubor, kód hry zůstává MIT.
- Skript `tools/astronomy/build_star_catalog.py` (čistý Python 3, 0 externích balíčků) stáhne oficiální `hygdata_v41.csv` z GitHubu Astronomy Nexus (nebo použije lokální kopii přes `--input`), spočítá SHA-256 vstupu, vynechá Slunce (`id == 0` / `proper == "Sol"` / `mag < -2.0`), vyfiltruje platné hvězdy `mag <= 6.0`, seřadí je vzestupně podle magnitudy a vygeneruje:
  - `data/astronomy/hyg_stars.bin` — kompaktní binární formát (`AST1` hlavička, 16 B/hvězda: `float32 ra_rad`, `float32 dec_rad`, `int16 vmag_milli`, `int16 bv_milli`, `uint16 hr_id`, `uint16 flags`; HYG `ra` v hodinách → `ra_rad = ra * π/12`, `dec` ve stupních → `dec_rad = radians(dec)`). Díky seřazení podle magnitudy může hra v runtime číst libovolný prefix podle limitní magnitudy (např. `5.5` ≈ 2 865 hvězd) bez přegenerování souboru.
  - `data/astronomy/MANIFEST.json` — zdroj a URL, licence (CC BY-SA 4.0 jen pro datový soubor), atribuce, SHA-256 vstupu i výstupu, počet hvězd, rozsah magnitud a kontrolní tabulka vč. Mintaky (HR 1852, δ Ori, Dec −0,299°).
  - `data/astronomy/ATTRIBUTION.txt` — čitelná atribuce (David Nash / Astronomy Nexus, HYG v4.1 + zdrojové katalogy).
  - `data/astronomy/LICENSE` — úplné znění CC BY-SA 4.0 s vymezením rozsahu (jen datový katalog; kód hry MIT). Všechny čtyři soubory jsou v `include_filter` export presetů.

---

## 3. Architektura Astronomical Sky

Čisté vrstvení s nulovými cykly `preload` a úplným oddělením astronomického modelu od 3D rendereru:

```
[GraphicsSettings / CLI / UI] ──► SkyState (nastavení + živý stav)
                                       │
[WorldState: season, evening,          ▼
 season_auto_remaining, weather] ──► SkyTime (zdroj data/času + poloha)
                                       │ (jd_utc, lat, lon, night_factor)
                                       ▼
[data/astronomy/hyg_stars.bin] ──► StarCatalog (čistá data J2000)
                                       │
                                       ▼
                                    SkyMath (čistá matematika: JD, GMST/LST,
                                             precese J2000→date, Basis, B-V barvy)
                                       │ (celestial_to_world_basis: Basis)
                                       ▼
                                 AstronomicalSky (scripts/view3d/)
                                  + starfield.gdshader (1 ArrayMesh, 1 draw call)
```

### 3.1 Zdroj data, času a polohy (`scripts/astronomy/sky_time.gd`)
- **Výchozí poloha virtuálního světa:** střední Evropa — **49,0° s. š. (`latitude_deg = 49.0`), 16,0° v. d. (`longitude_deg = 16.0`)**. Jde o virtuální polohu herního kolejiště, nikoli o polohu uživatele (žádné GPS ani síťové dotazy).
- **Časová pásma a UTC:** interní kanonická reprezentace je **UTC** (`unix_utc: float` / `jd_utc: float` v 64bitovém GDScript `float`). Převod civilního místního času používá explicitní `utc_offset_minutes` (výchozí středoevropský standardní čas `+60` min = CET, v létě `+120` min = CEST nebo automatický přepočet podle EU pravidla letního času u režimu `game`, resp. systémový `Time.get_time_zone_from_system()` v režimu `real`). Přechody přes půlnoc, konec měsíce, konec roku a přestupné roky řeší přímo kalendářní/JD matematika.
- **Podporované časové režimy (`SkyState` / `SkyTime`):**
  1. `game` *(výchozí pro astronomickou oblohu)*: datum z herního `season` (`spring` → 15. 4., `summer` → 15. 7., `autumn` → 15. 10., `winter` → 15. 1.; při zapnutém `season_auto` plynulý průchod 91denním oknem daného ročního období podle `season_auto_remaining`!), místní hodina plynule plyne nočním časem (výchozí start 22:00 místního času, nastavitelná rychlost plynutí, respektuje `simulation_paused`).
  2. `real`: aktuální reálné datum a čas zařízení převedené na UTC.
  3. `custom`: uživatelsky nebo deterministicky nastavené datum, čas a `utc_offset_minutes` (hlavní režim pro testy, rendery, porovnání variant a experimentální prohlídku).
  4. `real_date_game_time`: skutečné kalendářní datum zařízení kombinované s herní noční hodinou.
  5. `classic` *(na úrovni `sky_mode`)*: klasická původní herní obloha (beze změny chování oproti `main`).

### 3.2 Astronomické výpočty (`scripts/astronomy/sky_math.gd`)
- **Nezávislé na rendereru a uzlech** (`extends RefCounted`, testovatelné v headless Godotu).
- **Juliánské datum (`julian_date`):** přesný proleptický gregoriánský převod z UTC.
- **Hvězdný čas (`gmst_rad`, `lst_rad`):** polynom IAU 1982 GMST (Meeus kap. 12; stejná forma jako ERFA `gmst82`), párován s precesí IAU 1976 (přesnost < 0,1″ pro staletí kolem J2000), `LST = fposmod(GMST + deg_to_rad(longitude_deg), TAU)`. Pevné kontrolní hodnoty GMST82 mimo J2000 a reference pro Mintaku (HR 1852, Dec −00°17′57″) hlídají testy proti nezávislé python implementaci.
- **Precese J2000 → epocha data (`precession_matrix_j2000_to_date`):** standardní IAU 1976 Lieske matice (`ζ, z, θ`) — 3×3 matice počítaná 1× za aktualizaci sféry; odstraňuje chybu ~0,36° (u Polárky ~0,11° v deklinaci) mezi epochou katalogu J2000.0 a rokem 2026+.
- **Jednotná orientace hvězdné sféry (`celestial_to_world_basis`):** jediná 3×3 pravotočivá ortonormální matice (`det = +1`), která převádí libovolný jednotkový J2000 vektor hvězdy na Godot 3D směr `(E = +X, Up = +Y, N = -Z)`.
  - Pro Polárku (`Dec ≈ +89,26°` v J2000, `+89,37°` v 2026) na 49° s. š. leží severní nebeský pól přesně na `Az = 0°` (`-Z`), `Alt = +49°`.
  - Hvězdy vycházejí na východě (`+X`), kulminují na jihu (`+Z`), zapadají na západě (`-X`) a kolem Polárky se otáčejí proti směru hodinových ručiček.
- **Barva hvězd (`bv_to_color`):** aproximace černého tělesa podle indexu `B-V` (Ballesteros) s jemnou desaturací odpovídající malebnému výtvarnému stylu Vláčků (teplá krémová/jantarová pro Betelgeuze, Aldebaran, Arcturus; chladná modrobílá pro Sirius, Rigel, Vegu).

### 3.3 Srovnání 3 technických variant vykreslování (Etapa I)

| Kritérium | Varianta A: Katalog hvězd (`1× ArrayMesh` + spatial shader) | Varianta B: Textura oblohy (equirectangular `Sky` / dome) | Varianta C: Hybrid (textura pozadí + `1× ArrayMesh` jasných hvězd) |
|---|---|---|---|
| **Draw calls** | **1** (jediný sloučený `ArrayMesh`, 0 uzlů na hvězdu) | 1 (součást `Sky` passu nebo dome) | 2 (pozadí + `ArrayMesh` hvězd) |
| **GPU fill-rate na Tab A7** | **Minimální (< 1 % obrazovky):** kreslí se jen ~350–600 malých quadů v zorném poli (pod horizontem 0) | **Vysoký (100 % pixelů oblohy):** `atan` + `asin` + texture sample na každý pixel oblohy | Střední–vyšší (nízkorozlišovací textura na pozadí + quady) |
| **Sky radiance invalidace** | **Žádná** (nezasahuje do `Sky` shaderu při rotaci) | Riziko invalidace při rotaci v `Sky` shaderu (nutno řešit dome meshem nebo `PROCESS_MODE`) | Stejné riziko u `Sky` vrstvy, pokud není samostatný dome |
| **Ostrost a malebnost** | **Výborná:** měkké kruhové hvězdy s plynulou velikostí dle magnitudy, bez pixelace i na 80 % rozlišení Tab A7, čistá změna stylizace a volitelné blikání | Horší: v 2K rozmazané body (~0,18°/px), v 4K aliasing/problikávání slabých hvězd při pohybu kamery | Dobrá pro jasné hvězdy, ale pozadí bez Mléčné dráhy v Etapě I jen zbytečně přidává paměť a fill-rate |
| **Velikost v APK / VRAM** | **~80 KB v APK**, ~0,5 MB vertex buffer ve VRAM | ~0,5–2,5 MB v APK, 4–16 MB VRAM | ~0,3–1,0 MB v APK, 2–6 MB VRAM |
| **Přesnost & Etapa IV (Planetarium)** | **Přímá:** každá hvězda má přesné J2000 + HR ID pro výběr a spojnice souhvězdí | Nedostatečná (textura nemá identitu hvězd) | Přímá pro jasné hvězdy |

**Předpokládaná preferovaná architektura (ověří se praktickými prototypy A, B, C):**
- **Etapa I:** **Varianta A** (1 statický `ArrayMesh` hvězd z BSC5, rotovaný 1 maticí `Basis` mimo kritickou smyčku, s hloubkou na nekonečnu a plynulou atmosférickou extinkcí u horizontu) jako nejrychlejší, nejostřejší a nejúspornější řešení pro Galaxy Tab A7.
- **Připravenost na Etapu III:** rozhraní `AstronomicalSky` umožňuje v Etapě III bez přepisování doplnit samostatnou volitelnou vrstvu Mléčné dráhy (hybridní model **Varianty C**, kde pozadí nese jen nízkofrekvenční stylizovanou Mléčnou dráhu z NASA SVS 4851 a hvězdy zůstávají z Varianty A).

*(Naměřené výsledky praktických prototypů A/B/C budou doplněny v oddílu 5 po dokončení experimentu.)*

---

## 4. Dlouhodobý plán etap (Astronomical Sky I–V)

### Etapa I – Starfield + režim Noc *(dokončeno, sloučeno do `main`, vydání `0.38.0`)*
- **Rozsah (hotovo):** Reprodukovatelný offline import HYG Database v4.1 (`data/astronomy/hyg_stars.bin`, 5 070 hvězd, 81 136 B, CC BY-SA 4.0 datový soubor + `LICENSE`, `ATTRIBUTION.txt`, `MANIFEST.json`); čistý astronomický model (`SkyTime`, `SkyMath`, `StarCatalog`, `SkyState`); praktické srovnání variant A/B/C; samostatný 2D/3D noční režim (`day_phase`, `WorldStore.VERSION := 42` s migrací v41→v42) při zachování Dne a Večera (se soumrakovým objevováním nejjasnějších hvězd); integrace Varianty A (`1× ArrayMesh` + `starfield.gdshader`) a shader-free fallbacku `standard` (`StandardMaterial3D` s tangentními quady, 250ms throttlem a horizontálním guardem ≤ 0,30°); 3 úrovně výtvarné stylizace (`subtle`, `storybook` výchozí, `vivid`) + volitelné jemné blikání; zachování klasické oblohy a přepínač; experimentální ovládání ve 3D; deterministické CLI přepisy; nezávislé referenční testy; vizuální rendery všech 4 období, Den/Večer/Noc (2D i 3D), kabiny a horizontu; A/B výkonnostní měření na PC a Galaxy Tab A7; 3 kola nezávislého review (Sol 6.2 Medium).
- **Závislosti:** Stávající `WorldState`, `WorldView`, `ViewMode`, `GraphicsSettings`, `export_presets.cfg`.
- **Akceptační kritéria:** Rozpoznatelná souhvězdí (Velký vůz, Kasiopeja, Orion v zimě, Letní trojúhelník v létě, Pegas na podzim, Lev na jaře), Polárka v ~49° výšky na severu (`-Z`), správná rotace bez zrcadlení, rozdíl mezi 4 obdobími, plynulý pohyb v noci, přirozený přechod den/noc, 100 % offline, nezávislé testy v přesnosti < 0,1°, výkonnostní režie ≤ 0,5–1,0 ms na Tab A7, čisté nezávislé review (Sol 6.2 Medium).
- **Rizika:** `gl_compatibility` OpenGL ES 3.0 chování hloubky/shaderu na Adreno 610 (nutno ověřit přímo na Tab A7); čitelnost hvězd vs. noční krajina (nesmí přehlušit vláčky a osvětlené domky); zahrnutí `.bin` v `export_presets.cfg`.
- **Výkonový dopad:** Cíl ≤ 0,5–1,0 ms na snímek na Tab A7, 1 draw call, ~80 KB v APK.
- **Testování:** Nová tematická sada / kontroly astronomie + `world_store` + `view` + `UI` + plná regrese `Full` a `Play` + A/B benchmark PC/Tab A7.

### Etapa II – Moon & Sun *(připravováno; neimplementovat před praktickým vyzkoušením Etapy I)*
- **Rozsah:** Skutečná poloha Slunce a Měsíce (algoritmy MIT `cosinekitty/astronomy` v čistém GDScriptu); fáze Měsíce (osvětlený srpek/úplněk s realistickou orientací vůči Slunci — shader na 1 quadu); východ a západ Slunce i Měsíce; přirozený soumrak (občanský/nautický/astronomický) a plynulé rozsvěcení hvězd podle výšky Slunce; přiměřené jemné měsíční osvětlení scény; volitelná sezónní délka dne a noci (dlouhé letní večery, dlouhé zimní noci) a plynulý cyklus `ráno → den → večer → noc → ráno` při plném zachování nezávislého herního přepínače Den/Večer/Noc.
- **Podněty z vizuálního hodnocení Etapy I (k řešení v Etapě II, v rámci výkonnostního rozpočtu Galaxy Tab A7 bez plošného přidávání nákladných dynamických světel):**
  1. Doladit noční atmosféru ve 2D, která nyní působí spíše jako potemnělý den.
  2. Ve 3D posílit kontrast mezi studeným modrým nočním prostředím a teplým světlem oken, lamp, stanic a vláčků.
  3. Zachovat dobrou čitelnost krajiny, kolejí, silnic a stavebních náhledů.
  4. Prověřit přirozenost nočních stínů v návaznosti na skutečnou polohu a fázi Měsíce.
  5. Přidat jemné stříbrné odlesky Měsíce na vodní hladině.
  6. Prověřit noční atmosféru při mlze, dešti a sněžení.
  7. Posoudit vzhled při jízdě z kabiny v hustě zastavěné krajině.
  8. Doladit finální podobu jednoduchého dětského ovládání a oddělit jej od pokročilého astronomického nastavení.
  9. Ověřit skutečný PowerVR fallback na Moto G73, jakmile bude zařízení dostupné.
  10. Provést delší živé ověření automatického střídání ročních období a dotykového ovládání na Androidu.
- **Závislosti:** Etapa I (`SkyTime`, `SkyMath`, `AstronomicalSky`).
- **Akceptační kritéria:** Poloha Slunce a Měsíce v přesnosti ≤ 0,2° oproti JPL Horizons / Astronomy Engine; správná fáze a natočení srpku Měsíce; plynulý přechod soumraku bez skokových změn osvětlení ani přestaveb 3D světa; přepínač zachovávající jednoduché dětské Den/Večer ovládání.
- **Rizika:** Změna směru `DirectionalLight3D` a stínových masek (`ground_shadows.gd` peče stíny pro pevný směr slunce!) — v Etapě II je nutné oddělit vizuální kotouč Slunce/Měsíce od drahého přepékání statických masek stínů (nebo aktualizovat jen barvu/energii světla a stíny nechat na pevných krocích / kabině).
- **Výkonový dopad:** +1–2 draw cally (Slunce + Měsíc), výpočet efemerid 1× za ~0,5–1 s (< 0,05 ms CPU), bez přepékání `ground_shadows` každý snímek.
- **Testování:** Referenční testy proti JPL Horizons / Astronomy Engine (rovnodennosti, slunovraty, nov/úplněk/čtvrtě, východ/západ ve 49°N 16°E), vizuální kontrola soumraku a měsíčního srpku, A/B benchmark na Tab A7.

### Etapa III – Deep Sky
- **Rozsah:** Mléčná dráha ve skutečné galaktické orientaci (stylizovaná nízkofrekvenční vrstva z NASA Deep Star Maps 2020 `SVS 4851`, ~150–400 KB); 5 pouhým okem viditelných planet (Merkur, Venuše, Mars, Jupiter, Saturn) s realistickou jasností a jemnou barvou (Venuše jako Jitřenka a Večernice, narudlý Mars, zářivý Jupiter); přirozená viditelnost objektů podle výšky Slunce, fáze a blízkosti Měsíce (měsíční svit tlumí slabší hvězdy a Mléčnou dráhu), oblačnosti a mlhy; výtvarná stylizace sladěná s malovaným stylem Vláčků.
- **Závislosti:** Etapa I + Etapa II (Slunce a Měsíc pro jas oblohy a planetární efemeridy).
- **Akceptační kritéria:** Orientace pásu Mléčné dráhy shodná s galaktickým rovníkem (Labuť/Střelec v létě vysoko, zimní rameno přes Kasiopeju/Oriona); polohy 5 planet v přesnosti ≤ 0,2° vůči JPL Horizons; přirozené pohasínání Mléčné dráhy za úplňku a soumraku.
- **Rizika:** GPU fill-rate vrstvy Mléčné dráhy na Adreno 610 (nutno měřit jako A/B a případně omezit rozlišení/vypínat na slabé GPU v nadhledu).
- **Výkonový dopad:** Cíl +≤ 0,5 ms na Tab A7 (1 nízko-polygonová sféra s malou ETC2/ASTC texturou, renderovaná jen v hluboké jasné noci).
- **Testování:** Referenční testy planet proti JPL Horizons (včetně elongace Venuše — Jitřenka vs. Večernice), A/B GPU měření vrstvy Mléčné dráhy na Tab A7, vizuální porovnání úplňku vs. novu.

### Etapa IV – Planetarium
- **Rozsah:** Jemné spojnice souhvězdí (vlastní čistý MIT dataset nad HR čísly z BSC5); lokalizované české a anglické názvy souhvězdí a nejjasnějších hvězd/planet; volitelné informační popisky; klidný pozorovací režim oblohy (pohled nahoru bez překážejících prvků); identifikace vybrané hvězdy nebo planety ťuknutím (raycast na katalog v `SkyMath` bez kolizních uzlů!); krátké, srozumitelné vzdělávací informace vhodné i pro děti a rodiče.
- **Závislosti:** Etapa I (HR ID v katalogu), Etapa III (planety), připravenost na překlady z `PLAN.md`.
- **Akceptační kritéria:** Přesné napojení spojnic na polohy hvězd bez odchylek při rotaci; čistá lokalizace CZ/EN; ťuknutí spolehlivě identifikuje nejbližší jasný objekt v úhlové toleranci; nulový výkonový dopad při vypnutém režimu planetária.
- **Rizika:** Přehlcení obrazovky popisky na malém telefonu/tabletu; zhoršení čitelnosti dětského UI (režim musí být striktně volitelný a jedním ťuknutím vypnutelný).
- **Výkonový dopad:** Při vypnutí 0 ms; při zapnutí 1 `ArrayMesh` čar (`PRIMITIVE_LINES`, 1 draw call) + omezený počet viditelných popisků.
- **Testování:** Jednotkové testy spojnic (všechna HR ID v katalogu) a úhlového výběru hvězdy/planety, UI testy čitelnosti na rozlišení tabletu i telefonu.

### Etapa V – Sky Events
- **Rozsah:** Padající hvězdy; hlavní meteorické roje podle data (Kvadrantidy, Lyridy, Perseidy, Orionidy, Leonidy, Geminidy) vylétající ze svých skutečných radiantů (RA/Dec); detekce zajímavých konjunkcí jasných planet a Měsíce; zatmění Měsíce (zrudnutí v zemském stínu) a případně Slunce; jemné, nepovinné upozornění (malá ikona bez časového tlaku nebo povinných úkolů).
- **Závislosti:** Etapy I–III (kalendář, efemeridy Slunce, Měsíce a planet).
- **Akceptační kritéria:** Meteory roje mají skutečné radianty správně transformované přes `celestial_to_world_basis`; detekce známých historických/budoucích zatmění a konjunkcí souhlasí s Astronomy Engine / JPL; nenarušuje klidnou atmosféru hry.
- **Rizika:** Příliš časté nebo křiklavé efekty (meteory musí zůstat vzácnou, poetickou drobností); falešné spouštění událostí při rychlém přetáčení času.
- **Výkonový dopad:** Zanedbatelný (pár billboardových/čárových stop při průletu meteoru, vyhodnocení událostí 1× při změně data).
- **Testování:** Deterministické testy radiantů a časů známých zatmění/konjunkcí (např. Perseidy 12.–13. 8., Geminidy 13.–14. 12., konkrétní zatmění Měsíce), bez vlivu na běžný benchmark.

---

## 5. Výsledky prototypů, měření a review (Etapa I)

### 5.1 Realizace Etapy I (větev experiment/astronomical-sky nad e3bdbfb)

- **Katalog HYG v4.1:** `tools/astronomy/build_star_catalog.py` (čistý Python 3) stáhl oficiální `hygdata_v41.csv` (Astronomy Nexus, CC BY-SA 4.0 — viz licenční audit v sekci 2; původní BSC5 import byl v 2. kole review nahrazen) a zapsal `data/astronomy/hyg_stars.bin` (5 070 hvězd s mag ≤ 6,0; 81 136 B) + `MANIFEST.json` (SHA-256 vstupu i výstupu, kontrolní hvězdy vč. Mintaky) + `ATTRIBUTION.txt` + `LICENSE`. Offline replay: `--input <hygdata_v41.csv>`.
- **Čistý model** `scripts/astronomy/` (0 závislostí na `view3d/`/`Node`): `sky_math.gd` (JD proleptický gregoriánský, GMST IAU 1982 polynom, precesní matice IAU 1976 Lieske, pravotočivá Basis det = +1 s `N = -Z`, B-V barvy Ballesteros/Planck), `star_catalog.gd` (validace AST1), `sky_time.gd` (režimy game/real/custom/real_date_game_time, EU DST CES/CEST helper, pauza simulace), `sky_state.gd` (CLI `--sky-*`, preference přes `GraphicsSettings` sekci `[sky]`, atomický zápis; nikdy do uloženého světa).
- **Nezávislé reference:** `tools/astronomy/verify_references.py` — nezávislá implementace Meeus, *Astronomical Algorithms* 2. vyd. (JD kap. 7, HP kap. 12, horizontální souřadnice kap. 13) + precesní matice přes pasivní rotace; křížová kontrola Slunce proti **NASA JPL Horizons API** (DE441) 2026-07-15 10:00 UTC na 49°N 16°E sedí na 0,007°. Výstup `references.json` je zdrojem tolerancí (0,1°) v `tests/astronomy_checks.gd` (sada `view`, profily UI i Full).
- **Režim Noc (sjednoceno s bodem v PLAN.md):** kanonický `WorldState.day_phase` (`day`/`evening`/`night`, budoucí cyklus ráno→den→večer→noc→ráno připravený přes `twilight_factor`/`star_visibility`), zpětně kompatibilní `evening` getter (true i v Noci — všechna světla svítí bez nového dynamického světla), `WorldStore.VERSION := 42` s migrací v41→v42, paritní testy v `world_store_test.gd`. Večer je 100 % zachován; v astronomickém režimu se v něm při `star_visibility ≈ 0,28` objevují jen nejjasnější hvězdy (práh ~2,0 mag) a při Večer↔Noc plynule přibývají. Noc: malebná půlnoční modř 3D (`#0c1830`/`#1e3150`, zataženo `#182438`/`#28364c`, ambient `#7b95c4` ×0,21, klíčové „měsíční“ světlo ze stávajícího `sun` `#9bb4dc` ×0,11, natočení −22° (stejné jako večer — shodné stíny)), 2D závoj `Color(0.05, 0.10, 0.24, 0.52)`. **Vizuální režim je nezávislý na astronomickém čase:** Noc ukáže hvězdy pro čas z `SkyTime` i při hře ve skutečném dni.
- **Renderer A v produkci:** `scripts/view3d/astronomical_sky.gd` + `starfield.gdshader` — 1× ArrayMesh (Vmag ≤ 5,5; 2 865 hvězd), 0 uzlů na hvězdu, rotace jedné Basis, extinkce u horizontu, útlum počasím, 3 stylizace, jemné blikání nejjasnějších. **Nález z PC renderů:** přímý přepis `POSITION.z = POSITION.w * 0.9999` v `gl_compatibility` (reversed-Z) hvězdy nesprávně umisťoval; proto je sféra vycentrovaná na kameru a škálovaná těsně pod `camera.far` (kabina far = 250, nadhled maxf(250.0, _distance * 3.0)) s přirozenou hloubkou — geometrie hvězdy přesně zakrývá (ověřeno na renderech: střechy, domky, kabina), pod horizontem nejsou vidět.
- **Fallback bez shaderu** (`pick_renderer`, vzor `PersonWalk.pick_technique`): na PowerVR BXM-8-256 (`DeviceProfile.shadow_workaround_required`) volí `auto` cestu `standard` — `StandardMaterial3D` (unshaded, additive, vertex colours, 16×16 měkká tečka z kódu) na 1 sloučeném meshi jen hvězd nad horizontem (`y > 0,015`, extinkce a práh magnitudy zapečené do alfa), sféra 180 (u kabiny těsně pod far), quady tangentní k sféře — otáčení kamery přestavbu nikdy nevyvolá, přestaví se jen při otočení hvězdné sféry ≥ 0,25° nebo změně viditelnosti/stylu/počasí. Vynucení přes `--sky-renderer=`. Porovnání `fallback_standard.png`.
- **Doladění po review renderů (2. kolo):** shader přešel na `blend_add` (shodně s fallbackem) a sdílená percepční křivka velikosti/jasu drží slabé hvězdy na minimu 0,0028 rad, souhvězdné hvězdy (mag 1,5–3,2) čitelné (~0,0044–0,0065 rad, jas 0,75–1,35) a 1. magnitudy se zářivým halem (~0,0070–0,0095 rad); presety `subtle`/`storybook`/`vivid` se výrazně liší (jas, velikost, saturace i posun magnitudového limitu) a fallback nově bere i `brightness`/`saturation` presetu. Noční horizont v `world_view.gd` rekalibrován (`_ground_lit` 0,13/0,18/0,30, `_ground_far_lit` 0,16/0,22/0,36) — šev na sněhu i louce zmizel. Sezónní rendery mají novou kompozici (pohled J/JV, obloha ~50 % záběru).
- **Ovládání:** 3. řádek Prostředí má `[Den, Večer, Noc, Obloha]` (stále 3 řádky); ve 3D Večeru/Noci s astronomickou oblohou nenápadné tlačítko otevírá kompaktní panel (Den/Večer/Noc, období, noční hodiny 21/23/01/03 ±1h, pauza, stylizace, blikání, obloha, stavový řádek). Výchozí `sky_mode = "astronomical"`; režim `classic` zachovává původní večerní oblohu beze změny.
- **Rendery** (`tools/astronomical_sky_capture.gd`, vždy `model_lod_enabled = true`, 22:30): `%TEMP%\vlacky-astronomical-sky-renders\` — 4 období v Noci, classic vs astronomical, kabina, horizont, 3 styly, sever s Polárkou, fallback a Den/Večer/Noc ve 3D i 2D (19 snímků).

### 5.2 Srovnání prototypů A/B/C (PC, RTX 4060 Laptop, 1600×900, stejný svět a kamera)

Sonda `experiments/view3d/sky_variants_probe.gd` (výstupy `%TEMP%\vlacky-sky-variants\`); baseline scény 39 draw calls.

| Varianta | Draw calls přidané | Čas snímku mean / P95 | Asset / VRAM odhad | Vizuální kvalita |
|---|---|---|---|---|
| A: katalog mesh + shader | +1 teoreticky (API delta 0 v kompatibilním rendereru) | 8,33 / 8,52 ms | bin 81 KB, mesh ~338 KB | měkké kulaté body v každém rozlišení |
| B: textura 2048×1024 | +1 naměřeno | 8,33 / 8,51 ms | ~8 MB (+mipmapy) | hranaté obdélníkové hvězdy |
| C: textura 1024×512 + jasný mesh | +1 naměřeno (teoreticky 2) | 8,40 / 8,48 ms | ~2 MB + ~20 KB | hranaté pozadí, ostré popředí |

Časy jsou na PC stropu vsync 120 Hz, scéna je malá — nerozhoduje na PC, rozhodne Galaxy Tab A7 (benchmark navazuje po kontrole renderů). **Zvolena Varianta A pro Etapu I** (nejostřejší v každém rozlišení, nulový přenos textury, připravená na budoucí mléčnou dráhu z C v Etapě III); B/C by na slabém GPU ušetřily vertex shader, ale platí se VRAM a rozmazáním/hranatostí při otáčení pohledu.

### 5.3 Základní A/B benchmark výkonu (PC + Galaxy Tab A7, 2026-12-13)

Měřeno přes `hitch_gameplay` (fixture `regular`, reálný čas, `FrameGuard off`, `-HitchNoProbes`, rozjetá vozidla ověřená ujetou vzdáleností) s novými přepínači `-SkyBenchPhase/-SkyBenchMode/-SkyBenchRenderer` (PC) a `sky_phase/sky_mode/sky_renderer` v request JSON (Android) — jedno APK, běhy přes `-ReuseInstalled`. Plná čísla: [benchmarks/astronomical-sky-i-2026-12-13.json](benchmarks/astronomical-sky-i-2026-12-13.json).

| Zařízení / pohled | Noc classic mean/P95 | Noc shader mean/P95 | Noc standard mean/P95 |
|---|---|---|---|
| Tab A7 near | 24,16 / 26,20 ms | 23,92 / 26,33 ms | 23,90 / 25,66 ms |
| Tab A7 cab | 26,42 / 32,68 ms | 25,89 / 32,27 ms | 25,88 / 32,56 ms |
| PC near (uncapped) | 4,86 / 5,31 ms | 5,68 / 6,69 ms | 5,67 / 6,54 ms |
| PC cab (uncapped) | 4,59 / 5,20 ms | 5,45 / 6,26 ms | 5,76 / 7,08 ms |

Večer classic vs shader: Tab A7 near 23,84/25,79 vs 23,92/26,01 ms, cab 25,78/32,12 vs 25,94/32,84 ms; PC near 5,83/6,31 vs 4,57/5,25 ms, cab 5,80/6,89 vs 5,68/6,80 ms. Draw calls: hvězdné pole přidává +1 až +3 (Tab) resp. +3 až +5 (PC). Na Tab A7 je dopad v mezích variability běhů (opakovaný běh shaderu: near 23,94/25,90, cab 25,93/32,91 ms); logcat bez chyb kompilace `starfield.gdshader` na Adreno 610. Velikost APK 104 629 374 B, přidaná data katalogu ~86 KB (0,08 %). Během měření odhalen a opraven limit logcatu ~1 KB u `VIEW3D_META` (pole `hitch` nově jezdí v `VIEW3D_META_TEXT`).

**Potvrzení po nezávislém review (11 nálezů zapracováno, nové APK s HYG v4.1, 20 s běhy):** Tab A7 Noc classic near/cab mean/P95 23,90/26,11 a 25,50/30,35 ms; Noc shader 23,99/25,87 a 25,67/30,64 ms; Noc standard 23,83/25,98 a 25,65/30,33 ms — beze změny závěru (dopad v mezích variability běhů, logcat čistý). Velikost APK 104 640 328 B. Regrese `Full`: 11 355 kontrol, 0 selhaných sad.

### 5.4 Otevřená rizika (Etapa I)

- Ověření fallbacku `standard` na skutečném PowerVR zařízení (Moto G73) zatím chybí — na Tab A7 (Adreno) běží stejně rychle jako shader; na PowerVR je určen právě jako bezpečná cesta bez vlastního shaderu.
- Equirekt prototypů B/C je srovnávací, ne produkční (orientace UV sféry jen přibližná).
- UT1 ≈ UTC (chyba < 1 s), bez nutace a bez vlastní paralaxy — pro malebnou oblohu postačující; přesná Poloha v testech má toleranci 0,1°.

### 5.5 Průběh nezávislého review (Sol 6.2 Medium)

Verdikt prvního kola zněl „Schválit po opravě“ (stav `bfce54b`). Vypořádané nálezy:

- **[Bloker] Licence katalogu:** BSC5 zamítnut po auditu (NASA HEASARC u BSC5P nedokládá práva Yale/autorů) → přechod na **HYG Database v4.1** pod CC BY-SA 4.0 výslovně jen pro datový soubor `hyg_stars.bin` (kód hry zůstává MIT), vč. `data/astronomy/LICENSE` s úplným zněním licence.
- **[Vysoké] 32bit JD:** okno sezóny v `Vector2` zaokrouhlovalo JD na 6hodinové kroky a zahazovalo pásmo → `Dictionary` 64bit floatů + přesné UTC testy (CET/CEST).
- **[Vysoké] Přestavby fallbacku:** `season_auto` a fade Večer↔Noc přestavovaly mesh každý snímek → rotace přes `basis * built_basis.inverse()`, časový throttle, počítadlo `standard_rebuilds` a test ≤2 přestaveb za 60 kroků.
- **[Střední] Časy:** DST vyhodnocováno nad výsledným UTC okamžikem, spojitý cyklus zima→jaro bez skoku o rok, pauza zamrazí JD ve všech režimech (vč. panelového údaje).
- **[Střední] Ostatní:** prázdný mesh a lazy inicializace rendereru, noční stíny −22° shodné s večerem, benchmark `auto` přes `pick_renderer` + `sky_renderer_resolved`, `SkyState` bez závislosti na `view3d` (`to_dict`/`from_dict` + perzistence custom času), GMST správně označeno IAU 1982 (+ pevné hodnoty ERFA gmst82 a reference Mintaky), kolečko myši nad panelem spotřebováno, paritní test Noci přes disk + Zpět/Znovu, `far` dokumentováno správně.

Druhé ověřovací kolo (`4ccd8fd`) potvrdilo všechna hlavní vypořádání a potvrzovací Tab A7 běhy zůstaly v mezích variability; třetí kolo (`3acf8eb`) dotáhlo hraniční detaily: čistý 250ms throttle fallbacku při 5min `season_auto`, horizontální guard rozdílné rotace (≤0,30°, spodní pásmo meshe `dir.y > 0,025`, takže žádný vrchol nikdy neklesne pod horizont), monotónní mapování jarní DST mezery a deterministický CET v podzimní dvojznačné hodině, panelový údaj odvozený ze zmrazeného JD a spotřebování kolečka nad panelem (bez propadu do 2D zoomu). Po tomto kole je sada review nálezů vyčerpána; regresní `Full` profil drží 100 % PASS.

---

## 6. Etapa II – architektonický kontrakt (vedoucí, 2026-12-13)

Závazné zadání pro všechna vlákna Etapy II (větev `experiment/astronomical-sky-ii` z `a514c18`). Změnu kontraktu schvaluje vedoucí; nesrovnalost se hlásí, neobchází.

### 6.1 Vrstvy

```
SkyTime (zdroj data a času, UTC JD)  ──►  SunMoon (čistý model, scripts/astronomy/sun_moon.gd)
       ▲ den. hodiny (Main/WorldState)          │ sun/moon: alt, az, dir (N=−Z, E=+X, Up=+Y), fáze, χ, události dne
       │                                         ▼
WorldState.day_phase + day_auto ◄── DayLight (čistý model, scripts/astronomy/day_light.gd)
                                         │ spojité parametry světla (bez uzlů a Godot zdrojů)
                                         ▼
            WorldView/_sync_environment (3D), Atmosphere (2D), AstronomicalSky (hvězdy, Slunce, Měsíc), voda
```

- `SunMoon` a `DayLight` jsou `RefCounted`, bez `Node`, scén a `view3d/`; preload jen ze `scripts/astronomy/`.
- Efemeridy se nepočítají v renderovací smyčce: stav Slunce a Měsíce nejvýš ~4× za sekundu (a při skoku času), události dne (východy, západy, soumraky) jednou při změně data, polohy nebo režimu.
- Vizuální hodnoty se mezi vzorky interpolují; žádná per-frame alokace ani přestavba.

### 6.2 Denní fáze a zdroj pravdy času

- `WorldState.DAY_PHASES := ["morning", "day", "evening", "night"]` (Ráno, Den, Večer, Noc). Uložená volba a nový `WorldStore.VERSION := 43` s migrací v42→v43 (nové fáze nelze číst starší verzí). `evening` getter = „svítí lampy a okna“: pravda pro Večer a Noc a pro Ráno, dokud je Slunce pod obzorem (živé pole `lights_on`, neukládá se; v ručním Ránu svítí).
- **Jediný zdroj pravdy data a času je `SkyTime`** (UTC JD). Datum dál určuje režim zdroje (`game` ze `season` + `season_auto` průběhu, `real`, `custom`, `real_date_game_time`); druhý kalendář nevzniká.
- **Ruční režim (výchozí pro nové i staré světy):** zvolená fáze ukotví denní hodinu ke kotvě vypočtené astronomicky pro aktuální datum a polohu: Ráno = východ Slunce − ~10 min (růžové rozednění), Den = dopoledne se Sluncem vysoko (výchozí vzhled Dne zůstává), Večer = západ + ~15 min, Noc = sluneční půlnoc − ~1,5 h (jako dosud „pozdní večer“). Uvnitř fáze čas plyne 1× (hvězdy se otáčejí jako v Etapě I), nejvýš do okraje okna fáze, pak stojí. **Ruční fáze má vždy přednost před hodinou ze zdroje** (i v režimu `real`): ze zdroje se bere jen datum. Nemůže tak vzniknout noční krajina s poledním Sluncem. Polární den/noc: kotva = nejnižší/nejvyšší Slunce dne, vzhled fáze zůstává výtvarný.
- **Automatický režim (`day_auto`, volba světa jako `season_auto`):** herní denní hodiny plynou rychlostí `24 h / day_auto_minutes` (předvolby 10 / 20 / 40 / 60 min, výchozí 20). Fáze se odvozuje z výšky a směru pohybu Slunce s hysterezí (orientačně Den ≥ +8°, Ráno/Večer −8°…+8° podle stoupání/klesání, Noc < −8°) a zapisuje se do `day_phase` **bez kroku historie a bez okamžitého uložení**. Zdroj `real` v automatu = skutečný čas zařízení (předvolba délky dne se neuplatní); `custom` = pevný okamžik (rendery, testy).
- **Sezónní délka dne (`seasonal_day_length`, preference):** zapnuto = herní hodiny plynou rovnoměrně v civilním čase (skutečně dlouhé letní dny, dlouhé zimní noci). Vypnuto (výchozí) = vyvážené časové zkreslení po úsecích mezi astronomickými událostmi (svítání, východ, poledne, západ, soumrak, půlnoc) s pevnými podíly herního dne; bez událostí (polární den/noc) rovnoměrně.
- **Ukládání:** `day_phase`, `day_auto`, `day_auto_minutes` jsou hodnotová pole prostředí v `EntityState` (uložení, Zpět/Znovu jako volba hráče). Herní denní hodiny (`day_clock`) ukládá jen `WorldStore` (jako `season_auto_remaining`), nikdy snímek historie; pole prostředí, která krok nemění, zůstávají při Zpět/Znovu živá (stávající mechanismus `Main._apply_history_state`). Automatický průběh nezakládá kroky historie ani mimořádná uložení (jen běžný autosave).
- **Pauza:** zastaví herní hodiny i datum (shodně s Etapou I, `simulation_paused`). **2D/3D:** hodiny žijí v `Main`/`WorldState`, ne v pohledu, a plynou v obou. **Restart:** obnoví `day_auto` a `day_clock` ze světa, `real` ze systému. **Ruční změna období:** datum skočí do nového okna, denní hodina zůstane. **Změna systémového času (`real`):** přepočet; skok > 2 min = okamžitý přechod bez pomalého prolnutí a nové vyhodnocení událostí dne.
- Preference oblohy (styl, poloha, zdroj času, sezónní délka dne, varianta Měsíce) zůstávají v `GraphicsSettings` `[sky]` (zařízení), ne ve světě.

### 6.3 Světlo, stíny, Slunce a Měsíc

- `DayLight` vrací pro (výška/azimut Slunce, výška a osvětlení Měsíce, fáze, režim, počasí) spojité parametry: barvy oblohy a horizontu, ambient, barvu/energii klíčového světla, `star_visibility`, `lights_on`, sílu stínů, sílu měsíčního odlesku a 2D paletu. Ruční fáze mají pevné klíčové snímky (Den a Večer odpovídají 0.38.0, nové Ráno, Noc s měsíční modulací); automat mezi nimi spojitě interpoluje.
- Noc: výtvarně komprimovaný měsíční svit (úplněk stříbřitě světlejší, nov tmavší) s pevnou minimální hratelnou úrovní; Měsíc pod obzorem nedává přímé světlo ani stín.
- **Stíny (výchozí strategie S1):** malované masky `ground_shadows` zůstávají ve dvou předpečených sadách (vysoké a nízké světlo); výběr sady podle výšky zdroje, síla stínu spojitě podle výšky Slunce/Měsíce, fáze Měsíce a počasí. Vizuální kotouč Slunce a Měsíce je vždy astronomicky přesný; směr herních stínů je aproximace. Přepékání masek při plynulém pohybu je zakázané; jiné strategie (kvantovaný azimut s pečením na pozadí) jen jako měřený experiment.
- Měsíc: 1 quad se shaderem stínujícím kouli podle skutečného směru ke Slunci (fáze i natočení srpku vycházejí z geometrie); shader-free cesta = malá CPU textura fáze přegenerovaná jen při změně > 1° / 0,5 %. Stylizace A/B/C mění jen zdánlivou velikost, kontrast a detail.
- Rozpočet: +≤ 1–2 ms P95 na Galaxy Tab A7 proti 0.38.0 ve stejném režimu, žádná invalidace sky radiance každý snímek, žádná nová dynamická světla.

### 6.4 Rozdělení práce

| Část | Obsah | Závislost |
|---|---|---|
| II-A | `SunMoon` + nezávislé reference (JPL Horizons) + testy | — |
| II-D2D | 2D paleta Ráno/Den/Večer/Noc, teplé ostrůvky, čitelnost, varianty | — (parametry jako vstup) |
| II-C | fáze Ráno, `day_auto`, `day_clock`, v43, `DayLight`, spojité 3D/2D prostředí, stíny S1 | II-A |
| II-B + II-E + II-D3D | Slunce a Měsíc ve 3D (varianty A/B/C, fallback), měsíční odlesk, noční 3D kontrast | II-C |
| II-F | jednoduché ovládání (2 varianty) + pokročilý panel | II-C |
| Ověření | rendery, A/B PC + Tab A7 (+ Moto G73), Full/Play, review Sol | vše |

---

## 7. II-A model Slunce a Měsíce (`scripts/astronomy/sun_moon.gd`, hotovo)

Čistý `RefCounted` model bez uzlů/scén/UI; preload jen ze `scripts/astronomy/` (`SkyMath`, `SkyTime`); vstup UTC JD + lat/lon ve stupních (východ +), světy N = −Z, E = +X, Up = +Y (křížově ověřeno proti `SkyMath.celestial_to_world_basis` v testech). **Podporovaný rozsah přesnosti: 1900–2100**; mimo něj funkce běží bez záruky.

- **ΔT:** polynomy Espenak–Meeus podle zlomkových let; `jd_tt_from_utc` = UTC + ΔT/86400 pro efemeridy.
- **Slunce:** zdánlivé geocentrické místo podle Meeus kap. 25 (nízká přesnost ~0,01°; RA/Dec of-date, zdánlivá ekliptikální délka, vzdálenost); topocentrická korekce vektorovým odečtem polohy pozorovatele (≤ 9″).
- **Měsíc:** GDScript port `CalcMoon` z Astronomy Engine (MIT, Don Cross; atribuce a plné znění licence v `scripts/astronomy/THIRD_PARTY.md` + hlavička `sun_moon.gd`) – zkrácená ELP řada, ekliptikální délka/šířka + horizontální paralaxa z koeficientu `sin π`, RA/Dec of-date přes střední šikmost. **Topocentrická paralaxa přesně** vektorově (geocentrická pozorovatele z geodetické šířky; hladina moře), bez řadových aproximací kap. 40.
- **Stavy:** `sun_state` / `moon_state` → `alt_deg`, `alt_apparent_deg` (Bennett/Saemundsson refrakce samostatně v `refraction_deg`), `az_deg`, `dir`, RA/Dec (topocentrické), vzdálenosti, zdánlivý průměr; Měsíc navíc osvětlený podíl k, fázový úhel, elongace, `waxing`, fáze 0..1 (0 nov, 0,25 první čtvrť, 0,5 úplněk, 0,75 poslední čtvrť; z geocentrické střední elongace), χ – poziční úhel jasného okraje od nebeského severu přes východ, parallaktický úhel q a χ−q vůči místní svislici (vše geometricky z tečných rovin, Meeus 48.5 ekvivalent).
- **Události dne:** `sun_events` / `moon_events(rok, měsíc, den, lat, lon, offset | EU DST)` → východ/kulminace (+výška)/západ, `always_up`/`always_down`, `day_length_hours`, sluneční poledne/půlnoc, občanský/nautický/astronomický soumrak (null, chybí-li přechod) jako UTC JD nebo null. Prahy h0: Slunce −0,833°, Měsíc 0,7275·π − 0,5667° (geocentrické výšky). Hledání: vzorkování 10 min + bisekce do 1 s, kulminace zlatým řezem – bez předpokladu jediného průchodu; civilní den EU DST má podle midnights 23/25 h. **JD se nikdy nesmí ukládat do `Vector2`** (float32 zaokrouhlí 2,46M na 6hodinové kroky – při vývoji odhaleno a opraveno; `civil_day_window_jd` proto vrací `Dictionary`).
- **Nezávislé reference:** `tools/astronomy/fetch_sun_moon_references.py` (jen vývoj; JPL Horizons DE441, `coord@399` + `SITE_COORD`, čistý Python 3 stdlib) → `tools/astronomy/sun_moon_references.json` (22 okamžiků: nov/první čtvrť/úplněk/poslední čtvrť 2026 nalezené interpolací horizontských ekliptických délek, dorůstající/ubývající srpek, pod obzorem, slunovraty/rovnodennosti 2026, šířky 0°/35°S/69,6°N/78°N, roky 1900 a 2100; 13 civilních dnů včetně DST 29. 3. a 25. 10. 2026, polární noci/půlnočního slunce, konce roku a dne bez západu Měsíce, vše 2min vzorky). USNO API při vývoji neodpovídalo (404), fáze/sezóny proto odvozeny přímo z Horizons. Testy `tests/sun_moon_checks.gd` (678 kontrol) v sadě `view`.
- **Naměřené maximální chyby proti Horizons** (sada view, 22 okamžiků / 13 dnů): Slunce 0,0103° (tolerance 0,05°), Měsíc topocentricky 0,0220° (tolerance 0,1°; požadavek ≤ 0,25° splněn s rezervou, maximum na krajních letech 2100), osvětlený podíl 0,00014 (≤ 0,005), χ 0,25° (≤ 2°), elongace ≤ 0,02°, události Slunce ≤ 0,56 min (≤ 2 min), události Měsíce ≤ 0,13 min (≤ 3 min), kulminační výšky v toleranci 0,1°/0,15°.
- **Cena:** jedno `sun_state` + `moon_state` ≈ 0,08–0,10 ms v debug headless běhu na PC (cíl < 0,05 ms platí pro release sestavení; ve hře se podle kontraktu §6.1 počítá nejvýš ~4×/s, tedy zanedbatelně); události jednoho dne Slunce+Měsíc ≈ 13 ms jednorázově při změně data/polohy. Reverzní ověření: s dočasně vypnutou paralaxou padá 81 ze 678 kontrol (chyby Měsíce 0,6–0,9°) – po vrácení opět 0 selhání.

---

## 8. II-C – denní fáze Ráno, automatický cyklus, čas a spojité světlo (hotovo)

Implementováno podle kontraktu §6.2–6.3 na větvi z tipu `experiment/astronomical-sky-ii` (`4f1f777`, obsahuje II-A a II-D2D); základní sada `view` před změnou: **6816 kontrol, PASS**.

- **Stav a ukládání (v43):** `WorldState.DAY_PHASES = ["morning","day","evening","night"]`; živé `lights_on` (nikdy se neukládá) stojí za kompatibilním `evening` getterem — svítí Večer, Noc a Ráno, dokud je Slunce u obzoru, v ručním Ránu vždy. `day_auto` (výchozí false) a `day_auto_minutes` ∈ {10,20,40,60} (výchozí 20) jsou hodnotová pole prostředí v `EntityState` (Zpět/Znovu jako volba hráče); `day_progress` ∈ [0,1), 0 = sluneční půlnoc, ukládá jen `WorldStore` jako `season_auto_remaining`, nikdy snímek historie. Migrace v42→v43 doplní výchozí hodnoty a `day_progress` z kotvy fáze (`SkyTime.ANCHOR_PROGRESS`: morning 0,176 / day 0,36 / evening 0,716 / night 0,943). Pole `evening` v JSON zůstává `day_phase != "day"`.
- **Čas (`SkyTime`, jediný zdroj pravdy):** Main řídí denní hodiny a cachuje `SunMoon.sun_events` aktuálního civilního data a polohy (PC ≈ 2 ms jednorázově). Ruční fáze kotví astronomicky: Ráno = východ − 10 min (okno +60 min), Den = sluneční poledne − 2 h (do západu − 30 min), Večer = západ + 15 min (do občanského soumraku, nejvýš +90 min), Noc = sluneční půlnoc − 1,5 h (okno 3,5 h); uvnitř fáze čas plyne 1× a u okraje stojí; ruční fáze má vždy přednost před hodinou zdroje, zdroj dodá jen datum. Polární náhrady berou transit/půlnoc. Automat: `day_progress += delta / (day_auto_minutes*60)`; vyvážené mapování (výchozí) dělí herní den mezi sluneční půlnocí, občanským úsvitem, východem, polednem, západem, soumrakem a další půlnocí na podíly Noc 9 % + 21 %, Ráno 12 %, Den 45 %, Večer 13 %; `seasonal_day_length` (preference `[sky]`, výchozí false) běží rovnoměrně civilně od sluneční půlnoci. Přechod přes půlnoc herního dne posouvá datum o den uvnitř okna období; změna období nuly posun ruší a ruční kotvu přepočítá na nové datum se zachovaným průběhem okna. `real` = systémový čas (skok > 2 min = okamžitý přechod), `custom` = pevný okamžik.
- **Automat v `Main._process`:** žádný krok historie a žádné `_request_save` (jen běžný autosave/checkpoint); odvození fáze z výšky a směru Slunce s hysterezí v `DayLight.derive_phase` (Den od +10°, Ráno při stoupání od −6°, Večer při klesání do −12°, Noc pod −12°); změna rychlosti zachovává `day_progress`; automat→ručně ponechá odvozenou fázi a nastaví její kotvu, ručně→automat začne z progress kotvy (bez skoku). Stejná výška Slunce při opakovaném vzorkování drží poslední směr (jinak by pauza/převzorkování obracela Večer v Ráno — odhaleno testem průchodu dnem).
- **Historie:** `_apply_history_state` nově slučuje i `day_phase`/`day_auto`/`day_auto_minutes` — krok, který denní pole neměnil, si při Zpět drží živou automatickou fázi; `day_progress` se nikdy neobnovuje. Test: N minut automatu = 0 kroků historie a 0 žádostí o uložení; Zpět stavebního kroku v automatu fázi nevrátí; výslovná volba fáze/automatu je plně undoovatelná.
- **`DayLight` (`scripts/astronomy/day_light.gd`, čistý `RefCounted`):** vstupy výška a stoupání Slunce (azimut je ve vstupu kontraktu, ale model jej zatím nepoužívá — směr klíčového světla zůstává ve dvou krocích S1), výška a osvětlený podíl Měsíce, režim, počasí, `soft_daylight`; výstupy barvy oblohy/horizontu/země, ambient, klíčové světlo, `shadow_low` s hysterezí (vstup < 12°, výstup > 18°), síla stínů, `star_visibility`, `lights_on`, `moon_light`, `phase_blend`. Ruční Den (tvrdý/měkký/zatažený) a Večer jsou přesně klíčové snímky 0.38.0 (test rovnosti); nové Ráno je růžovozlaté rozednění se studenějšími stíny a svítícími lampami; Noc moduluje komprimovaný měsíční svit kolem referenčního půlměsíce (nov tmavší, úplněk stříbřitě světlejší, pevné ambientní minimum), Měsíc pod obzorem dává nulové přímé světlo i stín a nulový `moon_light`. Automat mezi snímky spojitě interpoluje podle výšky Slunce.
- **3D (S1):** `WorldView._sync_environment` čte vzorek z `DayLight`; v automatu aktualizace nejvýš 4×/s s kvantizací 1/64, ruční změna hned. Horká cesta (follow-up měření): `WorldState.day_light_revision` (zvýšená jen při kvantizované změně vzorku, `DayLight.sample_changed`) umožňuje návrat hned na celočíselném porovnání bez jediné alokace — kvantizační klíč vzniká nejvýš při nové revizi; `ground_shadows.refresh` běží jen při změně sady, kvantované síly stínů (krok 0,02) nebo počasí. Prstenec horizontu je unshaded shader s fade v barvě vrcholu a dvěma barevnými uniformami: geometrie se staví jen při změně obdélníku desky (`horizon_builds`, test ≤ 2 za automatický den; původní prahová přestavba naměřila 50 přestaveb/den po 0,078 ms), změna světla = 2 zápisy uniform. Ambient zůstává `AMBIENT_SOURCE_COLOR` a odrazy vypnuté jako dosud; změny barev `ProceduralSkyMaterial` jsou omezeny stejnou kvantizací/throttlem (přímá GPU invalidace sky radiance se v headless měření nepozoruje — CPU cesta vzorku je změřená níže). `ground_shadows` vybírá sadu vysoká −55° / nízká −22° (yaw −35° beze změny) podle `shadow_low`, síla stínů spojitě ze vzorku; masky se za běhu nepřepékají, přepnutí sady počítá `shadow_set_switches` (test: nejvýš 2 za automatický den).
- **2D a hvězdy:** `Atmosphere` bere `phase_blend`, `moon_light` a `lights_on` ze vzorku (CLI náhled II-D2D zachován; hlavy lamp a okna řídí živé `lights_on` přes `evening`); `AstronomicalSky` bere `star_visibility` ze vzorku (fallback na fázový cíl pro holé `WorldState`), throttle fallbacku ≤ 2 přestavby/60 kroků drží (`astronomy_checks`). Toolbar přijímá `morning` bez nového tlačítka (ovládání řeší II-F); API `Main.set_day_auto(enabled, minutes)` je krok historie jako volba hráče a CLI `--day-phase=`, `--day-auto=`, `--day-auto-minutes=`, `--day-progress=`, `--seasonal-day-length=` jsou session-only přepisy pro testy a rendery.
- **Výkon (PC, headless debug):** jedno vzorkování Slunce+Měsíce+`DayLight` ≈ 0,16–0,18 ms průměr, P99 ≈ 0,21–0,25 ms; při 4×/s a 60 fps amortizovaně ≈ 0,012 ms/snímek (cíl < 0,1 ms splněn s rezervou); `SkyTime` auto resolve ≈ 0,02 ms/volání; události jednoho dne ≈ 2 ms jednorázově při změně data. Vzorkování běží jen při změně fáze/světla nebo 4×/s, jinak žádná práce. Follow-up horké cesty (PC, stejná sonda před/po): `WorldView._sync_environment` na snímek průměr 4,24 µs → 1,24 µs, P99 7 µs; přestavba geometrie prstence 0,069 ms (jen při změně desky), cachované volání s uniformami 0,001 ms; za automatický den 50 → 0 přestaveb horizontu.
- **Testy:** nové kontroly v `world_store_test.gd` (v43, migrace v42→v43 vč. starších řetězců, validace, 0 historie/0 uložení za automat, Zpět/Znovu v automatu, reload progress), `astronomy_checks.gd` (přesnost klíčových snímků Den/Večer, Noc nov/úplněk/pod obzorem, pořadí fází a ≤ 2 přepnutí stínů, kotvy a mapování, polarita, determinističnost 10 dnů < 1 s) a `view_test.gd` (Main průchod celým dnem, pauza, změna rychlosti, `season_auto` současně, ruční změna období, 2D/3D běh hodin, CLI). Reverzní ověření: mutace ambientu Dne a přímého světla podhorizontálního Měsíce shodily právě obě mířené kontroly. Cílené sady `Saving`, `view`, profil `UI` a závěrečné `Full` viz commit zprávy.

---

## 10. II-F – uživatelské ovládání denní fáze a pokročilé nastavení oblohy (hotovo)

Implementováno podle kontraktu §6 na větvi z tipu `2beb08b`. Logika času a světla II-C se nemění (§8); II-F jen přidává ovládání nad jejím API.

- **Jednoduché ovládání (menu Prostředí, třetí řádek „Světlo ve scéně“):** Ráno, Den, Večer, Noc a Automaticky. Ikony: Ráno = půlkruh Slunce nad obzorem s paprsky a šipkou nahoru, Automaticky = malé Slunce/Měsíc v kruhové šipce (`scripts/ui/icons.gd: draw_morning/draw_day_auto`, kreslené kódem jako sezónní ikony v liště; záměrně bez texturových konstant, aby držela kontrola katalogu ikon v `view_test`), Den = Slunce, Večer = Slunce/Měsíc, Noc = Měsíc; popisky Ráno/Den/Večer/Noc/Auto (jako sezónní Auto). Přepínač klasické/astronomické oblohy se z řádku přestěhoval do pokročilého panelu (akce `SKY_MODE` a signál zůstávají pro API/`activate`).
- **Varianty k porovnání (jen vývoj, `--day-controls=a|b`, výchozí a doporučená A):** A = řada pěti tlačítek (stejný tvar jako roční období + Auto); panel zůstává třířádkový a na úzkém displeji (320×360 v testu) těsný jako dosud. B = čtyři fáze + samostatný široký přepínač „Automaticky“ pod nimi (panel o řádek vyšší). Přepnutí za běhu umí `Toolbar.set_day_controls_variant()` (tlačítka se nepřidělávají, jen se přesune Automaticky mezi řádkem fází a vlastním řádkem). **Doporučení: varianta A** — stejná výška panelu na všech displejích, stejný mentální model jako sezónní Auto, jedno místo pro všechny volby; B je přehlednější pro rodiče, ale roste panel a dítě má dva řádky na jeden pojem. Rozhodnutí uživatele po prohlédnutí screenshotů; po volbě se druhá varianta odstraní.
- **Stavy a historie:** ruční fáze je plně zvýrazněná; v automatu je plně zvýrazněné Automaticky a aktuální fáze jen jemně (`ToolButton.soft_selected`, tenký rámeček na půl cesty k plnému zvýraznění). Ťuknutí na fázi (`day_phase_requested` → `Main._set_day_phase`) automat vždy vypne; Automaticky (`day_auto_requested` → `Main.set_day_auto` bez minut = naposledy zvolená délka, výchozí 20) je jeden krok Zpět/Znovu jako každá volba hráče — automatický průběh sám historie nezakládá (II-C, test v `advanced_play`). Vedlejší nález: Zpět/Znovu zavírá otevřené menu (stávající chování, test prostředí po Zpět znovu otevírá).
- **Pokročilý panel „Obloha“:** nový modální `scripts/sky_settings_panel.gd` (CanvasLayer 30, kreslení a vstup jako panel Zvuk), otevření z nabídky ☰ → řada *Pro rodiče* → tlačítko Obloha (`Action.SKY_SETTINGS`). Umístění v rodičovské řadě je záměr: přidání vlastního oddílu by panel ☰ prodloužilo o řádek a tlačítko Aktualizace by na výšce 720 spadlo pod viditelnou oblast (odhalily testy `update_checks`); v rodičovské řadě (zalamuje se 3+2 jako předtím) výška menu zůstává stejná. Funguje ve 2D i 3D (v 3D blokuje kameru přes `ViewMode.input_blocker` nastavený v `Main.set_view_mode`, dotyk řeší panel jako Zvuk) a na dotyk (posuv prstem, kolečko, Escape zavírá). Obsah: stavový blok (datum a místní čas, východ a západ Slunce, osvětlený podíl Měsíce v %, poloha), astronomická/klasická obloha, stylizace hvězd (Jemná/Malebná/Výrazná), blikání, tlačítko stylu Měsíce (níže), fáze dne, automatický běh a délka dne 10/20/40/60 min, pauza času oblohy, sezónní délka dne, zdroj času (Herní/Skutečný/Vlastní s krokováním ±1 den přes kalendář, ±1 měsíc s ořezem dne, ±1 hodina), zeměpisná poloha (předvolby Střední Evropa 49° s. š. 16° v. d. / Rovník / Severní Norsko 69,6° s. š. / Jižní polokoule 35° j. š. a kroky ±1° šířky se sevřením na pólech a ±1° délky s přetečením přes ±180°) a vývojová řada Etapy I (období a noční hodina, níže).
- **Ukládání:** preference panelu mění `sky_state` a přes `Main._apply_sky_preference` jdou do `GraphicsSettings [sky]` jako dosud (beze změny formátu), zároveň se zahodí cache událostí Slunce a přesampluje světlo; fáze, automat a jeho minuty a období jdou přes API II-C/svět jako kroky historie. Stavový řádek počítá `Main.sky_panel_status` z hodin II-C (JD + civilní offset; východ/západ z cachovaných `clock_events`, polární den/noc = „—“; Měsíc z `SunMoon.moon_state` `illuminated_fraction`).
- **Styl Měsíce (`moon_style`, II-B):** tlačítko je připravené a bezpečné i bez pole — panel existenci pole ověřuje přes `get_property_list` (`_has_moon_style`), bez něj jen ukáže hlášku „Styl Měsíce zatím není k dispozici (přidá II-B)“ a nic nenastavuje. **Po sloučení II-B:** v `sky_settings_panel.gd` nahraď `MOON_STYLE_CANDIDATES` skutečným seznamem stylů z `sky_state.gd` (cyklování už pak funguje a ukládá přes `preference_changed`); II-B zároveň musí přidat `moon_style` do `SkyState.to_dict/from_dict` a do klíčů `GraphicsSettings.sky_defaults`, jinak volba nepřežije restart.
- **Etapa I neztrácí nic:** malý panel v `view_mode.gd` zůstal beze změny (rychlé přepínání ve 3D za soumraku/noci) a jeho možnosti mají v pokročilém panelu protějšky: porovnání období (řádka Jaro–Zima přes `Main._set_season`) a noční hodina (21/23/01/03 a ±1 h). Jediný vědomý rozdíl: pokročilý panel noční hodinou mění jen preferenci `night_hour` a nepřepíná zdroj času na „herní“ jako panel Etapy I; v hodinách II-C přitom `night_hour` ruční kotva ani automat nepoužije (§6.2: ruční fáze má přednost před hodinou zdroje), takže jde o zachovanou vývojovou volbu Etapy I, ne o ovládání denní fáze.
- **Vztah k `season_auto`:** nezávislé cykly. `season_auto` (tlačítka období v Prostředí) posouvá datum uvnitř okna období a zdroj „herní“ z něj odvozuje datum; automatický den běží nad tím plynule dál a vzájemně se neruší (test II-C v `view` to kryje dál). Ruční volba období v panelu (jako v Prostředí) `season_auto` vypne stávajícím chováním `_set_season`; volba fáze/automatu `season_auto` nedotýká.
- **Opravená chyba II-C (minimální, s testem):** pauza času oblohy (`time_paused`, panel Etapy I i nový panel) v automatu nezastavovala `day_progress` — JD zamrzl, ale průběh běžel dál a po puštění skočil. `Main._advance_day_clock` teď v pauze oblohy vrací hned (manuální větev už zastavovala uvnitř `advance_manual_clock`); kryto v `view_test` (auto i manuál) a v `advanced_play` (panelová pauza).
- **Testy:** `advanced_play_test.gd` — `_day_controls` (dotyk na každou fázi a Automaticky, plné vs. jemné zvýraznění, Zpět/Znovu kolem automatu, 0 kroků historie za automatický průběh, varianta B přepínačem i dotykem, těsné usazení na 320×360) a `_sky_panel_checks` (otevření z ☰, skutečný dotyk na panelu, všechny ovládací cíle včetně vlastního data, předvoleb, sevření na pólu, pauzy, uložení preferencí do dočasného `GraphicsSettings` souboru, neškodné tlačítko Měsíce bez II-B); `view_test.gd` — pauza oblohy v obou režimech hodin a `_sky_panel_3d_checks` (panel ve 3D). Profil `UI` (world_input 292 + building 970 + view 6892 = **8154 kontrol**) prošel; při běhu pod zatížením paralelních worktree sadu view zpomaloval časovací guard Slunce/Měsíce (254–359 µs proti limitu 250 µs při cizích procesech Godot; nedotčený kód II-A, v klidu 161 µs), proto běžel s `-TimeoutSeconds 300`. Závěrečný profil `Full`: **12 411 kontrol, 0 selhání** (14 sad, `-Jobs 2`, 229 s). Screenshoty obou variant (Den/Noc/automat + panel + posunutý panel) na 2400×1080 a 2000×1200: `%TEMP%\vlacky-asky2-f\phone-*.png`, `tablet-*.png` (16 souborů; generuje je `--sky-ui-screenshot=` v `advanced_play_test`).
