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
| **Stellarium** (`Stellarium/stellarium`) | Referenční planetárium, vysoká přesnost. | Kód **GPL-2.0** (nekompatibilní s MIT!). Skycultures většinou **CC BY-SA / CC BY-ND** (často i Free Art License u ilustrací). | Kód ani CC BY-SA/ND skycultures **nelze** přebírat do MIT repozitáře. | Velké (desítky MB). | N/A (C++/Qt). | N/A. | Kód **nikdy**. Data skykultury `western` (spojnice) a ilustrace Johana Meurise **přehodnoceny v Etapě IV** jako samostatně licencované datové assety podle vzoru HYG (CC BY-SA datový soubor vedle MIT kódu) — podmínky ověřuje licenční audit IV-A/IV-B (§14.3); do ověření nic z nich nejde do produkce. |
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

### Etapa II – Moon & Sun *(dokončeno, sloučeno do `main`, vydání `0.39.0`; výsledky v §11–§12)*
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

### Etapa IV – Planetarium *(rozpracováno na větvi `experiment/astronomical-sky-iv`; podrobná koncepce a plán v §14)*
- **Rozsah:** Malé interaktivní planetárium uvnitř Vláčků pro předškolní děti, které neumějí číst: skutečná souhvězdí se spojnicemi (IV-A), profesionální ilustrace souhvězdí ze Stellaria (IV-B), režim pozorování oblohy s dotykovým výběrem a kompasem (IV-C), objevování bez čtení s volitelnými namluvenými českými názvy (IV-D), interaktivní dalekohled (IV-E) a nakonec malá hvězdárna jako herní stavba (IV-F).
- **Priorita:** krásné ilustrace souhvězdí, intuitivní ovládání, volné pozorování oblohy a interaktivní dalekohled. Hlasový doprovod je volitelný a jeho absence není blokátorem; zvuky zvířat se nedělají.
- **Závislosti:** Etapa I (HR ID a katalog HYG), Etapa II (Měsíc, fáze), Etapa III (planety, `SkyVisibility`, `visible_sky_objects()`).
- **Výkonový dopad:** Při vypnutém planetáriu a dalekohledu prakticky 0 ms (lazy inicializace); v režimu pozorování orientačně ≤ 1–2 ms na Galaxy Tab A7, celkový P95 ≤ 40 ms platí dál.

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

- **ΔT:** polynomy Espenak–Meeus podle zlomkových let přesně dle NASA tabulky (eclipse.gsfc.nasa.gov/SEcat5/deltatpoly.html, vč. kusů 1600–1800; pevné kontrolní hodnoty v testech s tolerancí 0,02 s); ΔT = TT−UT1, UT1 ≈ UTC; `jd_tt_from_utc` = UTC + ΔT/86400 pro efemeridy.
- **Slunce:** zdánlivé geocentrické místo podle Meeus kap. 25 (nízká přesnost ~0,01°; RA/Dec of-date, zdánlivá ekliptikální délka, vzdálenost); topocentrická korekce vektorovým odečtem polohy pozorovatele (≤ 9″).
- **Měsíc:** GDScript port `CalcMoon` z Astronomy Engine (MIT, Don Cross; atribuce a plné znění licence v `scripts/astronomy/THIRD_PARTY.md` + hlavička `sun_moon.gd`) – zkrácená ELP řada, ekliptikální délka/šířka + horizontální paralaxa z koeficientu `sin π`, RA/Dec of-date přes střední šikmost. **Topocentrická paralaxa přesně** vektorově (geocentrická pozorovatele z geodetické šířky; hladina moře), bez řadových aproximací kap. 40.
- **Stavy:** `sun_state` / `moon_state` → `alt_deg`, `alt_apparent_deg` (Bennett/Saemundsson refrakce samostatně v `refraction_deg`), `az_deg`, `dir`, RA/Dec (topocentrické), vzdálenosti, zdánlivý průměr; Měsíc navíc osvětlený podíl k, fázový úhel, elongace, `waxing`, fáze 0..1 (0 nov, 0,25 první čtvrť, 0,5 úplněk, 0,75 poslední čtvrť; z geocentrické střední elongace), χ – poziční úhel jasného okraje od nebeského severu přes východ, parallaktický úhel q a χ−q vůči místní svislici (vše geometricky z tečných rovin, Meeus 48.5 ekvivalent).
- **Události dne:** `sun_events` / `moon_events(rok, měsíc, den, lat, lon, offset | EU DST)` → východ/kulminace (+výška)/západ, `always_up`/`always_down`, `day_length_hours`, sluneční poledne/půlnoc, občanský/nautický/astronomický soumrak (null, chybí-li přechod) jako UTC JD nebo null. Souhrnné `sunrise/sunset` a `moonrise/moonset` jsou **první východ a první západ dne nezávisle** (den může začít s tělesem nahoře, ráno zapadne a večer znovu vyjde – např. Měsíc 1. 3. 2026 na 49°N: západ 05:55 CET, východ 15:15 CET; oprava review II-A); spárovaný interval zůstává samostatně jako `paired_rise_set` a délka dne se počítá z něj. Volající souhrnu (`SkyTime` vyvážené hranice a ruční kotvy, panel oblohy v `Main`) na běžných dnech vidí stejné pořadí východ < západ, na polárních tečnách může být první západ před prvním východem. Prahy h0: Slunce −0,833°, Měsíc 0,7275·π − 0,5667° (geocentrické výšky). Hledání: vzorkování 10 min + bisekce do 1 s, kulminace zlatým řezem, **zjemnění lokálního extrému mezi vzorky** (polární tečna: krátký průnik pod práh mezi dvěma vzorky se dohledá rekurzí na střed intervalu) – bez předpokladu jediného průchodu; civilní den EU DST má podle midnights 23/25 h. **JD se nikdy nesmí ukládat do `Vector2`** (float32 zaokrouhlí 2,46M na 6hodinové kroky – při vývoji odhaleno a opraveno; `civil_day_window_jd` proto vrací `Dictionary`).
- **Nezávislé reference:** `tools/astronomy/fetch_sun_moon_references.py` (jen vývoj; JPL Horizons DE441, `coord@399` + `SITE_COORD`, čistý Python 3 stdlib) → `tools/astronomy/sun_moon_references.json` (22 okamžiků: nov/první čtvrť/úplněk/poslední čtvrť 2026 nalezené interpolací horizontských ekliptických délek, dorůstající/ubývající srpek, pod obzorem, slunovraty/rovnodennosti 2026, šířky 0°/35°S/69,6°N/78°N, roky 1900 a 2100; 13 civilních dnů včetně DST 29. 3. a 25. 10. 2026, polární noci/půlnočního slunce, konce roku a dne bez západu Měsíce, vše 2min vzorky). USNO API při vývoji neodpovídalo (404), fáze/sezóny proto odvozeny přímo z Horizons. Testy `tests/sun_moon_checks.gd` (701 kontrol) v sadě `view`.
- **Naměřené maximální chyby proti Horizons** (sada view, 22 okamžiků / 13 dnů): Slunce 0,0103° (tolerance 0,05°), Měsíc topocentricky 0,0220° (tolerance 0,1°; požadavek ≤ 0,25° splněn s rezervou, maximum na krajních letech 2100), osvětlený podíl 0,00014 (≤ 0,005), χ 0,25° (≤ 2°), elongace ≤ 0,02°, události Slunce ≤ 0,56 min (≤ 2 min), události Měsíce ≤ 0,13 min (≤ 3 min), kulminační výšky v toleranci 0,1°/0,15°.
- **Cena:** jedno `sun_state` + `moon_state` ≈ 0,08–0,14 ms v debug headless běhu na PC podle zatížení (test hlídá medián 15 dávek s stropem 250 µs; cíl < 0,05 ms platí pro release sestavení a ve hře se počítá nejvýš ~4×/s, tedy zanedbatelně); události jednoho dne Slunce+Měsíc ≈ 13–50 ms jednorázově při změně data/polohy (záleží na zatížení stroje). Reverzní ověření: vypnutá paralaxa → 81 selhání; starý párovaný výběr souhrnu → 5 selhání vč. regrese 1. 3. 2026 – po vrácení vždy 0.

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
- **Výkon (PC, headless debug):** jedno vzorkování Slunce+Měsíce+`DayLight` ≈ 0,16–0,18 ms průměr, P99 ≈ 0,21–0,25 ms; při 4×/s a 60 fps amortizovaně ≈ 0,012 ms/snímek (cíl < 0,1 ms splněn s rezervou); `SkyTime` auto resolve ≈ 0,02 ms/volání; události jednoho dne ≈ 2–5 ms jednorázově při změně data. Vzorkování běží jen při změně fáze/světla nebo 4×/s, jinak žádná práce. Follow-up horké cesty (PC, stejná sonda před/po): `WorldView._sync_environment` na snímek průměr 4,24 µs → 1,24 µs, P99 7 µs; přestavba geometrie prstence 0,069 ms (jen při změně desky), cachované volání s uniformami 0,001 ms; za automatický den 50 → 0 přestaveb horizontu.
- **Opravy z nezávislého review (revize `aae78df`):** (P1.1) hranice vyváženého dne se staví vzestupně kolem téhož slunečního poledne z event-listů sousedních dat (`SkyTime.cycle_boundaries`; souhrnná pole vazbou „první událost v dni“ brázdí na DST/polárních dnech pozpátku — ověřeno monotónností JD pro oba přechody DST, rovník v UTC, 25. 10. 2026 i poláru; inverze JD→progress určuje i příslušný cyklus, takže kotva ruční Noci se nevodí oříznutím na 0 — Noc→Auto zachovává JD < 1 s). (P1.2) obě pauzy (simulace i oblohy) mrazí resolver času včetně zdroje `real` a vzorkování v Main stojí; zmrazení zachytí poslední rozlišený okamžik; `sky_panel_status` odvozuje datum, offset i události ze zobrazeného JD; reálný čas je injektovatelný (`now_unix` provider) pro testy přes půlnoc/přechod CET↔CEST. (P1.3) `DayLight.auto_blend` u kulminace cross-fadeuje stoupající/klesající větev (50/50 v kulminaci, vstup `culmination_alt_deg` z `transit_alt_deg` událostí), takže světlo je spojité i při kulminaci pod obzorem. (P2) dokončené prefetch úlohy se vždy vyzvedávají přes `wait_for_task_completion` (retire před zahozením i v `_exit_tree`); pod `season_auto` řídí datum jediný postup (fraction; progress se otáčí bez rollover offsetu, JD monotónní přes sezónní přechod i po restartu); směr Slunce se po skoku určuje lokálně (±4 min) a vzorek nese příznak `time_jump` (hvězdy snapují fade v `astronomical_sky`, kotouče II-B); vzorek nově vystavuje `window_warmth` (spojitá intenzita teplých oken z prahu lamp +1,5°, napojení v `world_view` dělá II-B).
- **Zásek přechodu fáze na Tab A7 (132,9 ms při Večer→Noc) opraven:** příčina bylo plné `_apply_environment()` po každé automatické změně fáze/lamp (na PC fixture `regular` rozpad: `_apply_appearance` 3,1 ms + `toolbar.set_environment` 1,1 ms z celkových 5,5 ms; ve 3D zbytečně, 2D se nekreslí). Automat teď bere lehkou cestu `Main._apply_light_change`: ve 3D jen příznak `_light_dirty_2d` (flush jedním plným apply při návratu do 2D), ve 2D jen světlem závislé vrstvy (features, vánoční světla stanic, auta) a levnou denní řadu toolbaru (`set_day_phase_light`). Ruční volba hráče i Zpět/Znovu zůstávají plné; počítadlo `full_environment_applies` v testu dokazuje 0 plných apply za automatický den ve 3D. PC přechodový krok před/po: Večer→Noc 6,07 → 0,23 ms, rozsvícení/zhasnutí lamp v Ránu 5,22 → 0,31 ms. Události příštího civilního data se předpočítávají na worker vlákně (`_start_next_day_prefetch`), takže půlnoc nestojí 6,69 → 0,23 ms. Přepnutí sady stínových masek běží dál porcovaně na pozadí (slice 10 ms/snímek, `refresh` volání ≈ 0,01 ms).
- **Testy:** nové kontroly v `world_store_test.gd` (v43, migrace v42→v43 vč. starších řetězců, validace, 0 historie/0 uložení za automat, Zpět/Znovu v automatu, reload progress), `astronomy_checks.gd` (přesnost klíčových snímků Den/Večer, Noc nov/úplněk/pod obzorem, pořadí fází a ≤ 2 přepnutí stínů, kotvy a mapování, polarita, determinističnost 10 dnů < 1 s) a `view_test.gd` (Main průchod celým dnem, pauza, změna rychlosti, `season_auto` současně, ruční změna období, 2D/3D běh hodin, CLI). Reverzní ověření: mutace ambientu Dne a přímého světla podhorizontálního Měsíce shodily právě obě mířené kontroly. Cílené sady `Saving`, `view`, profil `UI` a závěrečné `Full` viz commit zprávy.

## 9. II-B / II-E / II-D3D (hotovo, větev `relay/jsi-pracovn-agent-projektu-vl-ky-godot-4-4`)

Všechny tři části běží na rozhraní z §7 přes `AstronomicalSky.update_bodies(jd_utc, lat, lon, sky_brightness, weather)` (`scripts/view3d/astronomical_sky.gd`); po sloučení II-C (`2beb08b`) je živě krmí spojitý `DayLight` vzorek (viz integrační záznam níže), fázové mapování `sky_brightness_for_phase` (den 1,0 / ráno 0,75 / večer 0,5 / noc 0,0) zůstává fallbackem pro zdroje bez vzorku. Efemeridy se vzorkují nejvýš co 0,25 s herního času (lookahead pár + slerp směrů; `snap` vzorkuje přesně v okamžiku) – žádný výpočet v každém snímku, žádná invalidace sky radiance, kotouče se staví lazy (v klasické obloze nic nevzniká ani se nevzorkuje).

- **II-B Měsíc (shader):** jeden tečný quad (`scripts/view3d/moon_disc.gdshader`) stínující kouli skutečným směrem ke Slunci v rámu kvádru (x vpravo, y promítnutý zenit, z k pozorovateli): fáze i natočení srpku vyplývají z geometrie. Povrch je mapa **NASA SVS CGI Moon Kit** (SVS 4720, data LROC/LOLA, práce vlády USA – public domain; odvozenina 512×256 `data/astronomy/moon_surface_512.png`, VRAM/ETC2 import s mipmappy, v `include_filter` všech presetů; licence a SHA v `scripts/astronomy/THIRD_PARTY.md`), vzorkovaná normálou v nebesky-severním rámci (uniform `north_roll` = parallaktický úhel q, takže maria drží natočení oblohy). Ověření sondou i testy v 6 fázích: směr = `SunMoon.dir` (odchylka 0,0000°), podíl osvětlených pixelů z produkční `moon_illumination_at` = k (vždy ≤ 0,002), obrazový úhel jasného okraje = −(χ−q) přesně. **Hloubka/pořadí:** kvádry `top_level`, rodičováné pod nadřazený uzel oblohy (ne pod hvězdnou sféru – ta se ve dne skrývá celá), těsně uvnitř hvězdné sféry (0,98× poloměru, stejný reversed-Z argument §5.1); Měsíc píše hloubku (`depth_draw_opaque`, render_priority 2) a kreslí se přes aditivní hvězdy, takže terén/budovy/kabina jej kryjí přirozeně a hvězdy neprosvítají ani tmavou částí; earthshine je jen jemný modrošedý duch povrchu. Extinkce/teplejší barva u obzoru, útlum počasím (`weather_attenuation`), ve dne slabě viditelný podle `sky_brightness`.
- **Varianty `moon_style` A/B/C** (`SkyState.moon_style`, default **B**, CLI `--moon-style=`, `GraphicsSettings.sky_defaults`): A realistických ~0,52°, B ~2× (~1,04°), C ~3,5× (~1,82°, vyšší kontrast); poloha/fáze ve všech stejné. **Doporučení: B** – v 900p renderu je úplněk ~14 px a srpek varianty B už je jen ~1–2px proužek (u C dobře čitelný); A je na herní ploše téměř neviditelná. O vzhledu rozhoduje uživatel ze snímků `moon_full_style_{a,b,c}` a `moon_wax_crescent_c` v `%TEMP%\vlacky-asky2-b\` (skutečná cesta na disku `%TEMP%\vlacky-asky2-b\`).
- **II-B Slunce:** levný kotouč s měkkou září (`scripts/view3d/sun_disc.gdshader`, kvádr 4× poloměr kotouče), na astronomické poloze, u obzoru větší (až 1,5×) a teplejší, pod obzorem skryté, při zataženém počasí utlumené; žádné světlo do scény nepřidává a ve dne je bledé (`sun_sunrise`/`sun_sunset`/`moon_new_day` v renderu).
- **II-B fallback bez shaderu** (`pick_renderer` → `standard`, PowerVR): Měsíc = quad se `StandardMaterial3D` (unshaded, depth always, priorita 2) a CPU texturou fáze 96×96 (`build_fallback_moon_image`, stejná sférická geometrie + tatáž povrchová mapa navzorkovaná po dekompresi ETC2 jednou do malé kopie); přegenerování jen při změně >1° (elongace/obrazový úhel) nebo >0,5 % osvětlení **a** nejvýše 4×/s reálného času (stejný throttle jako hvězdná fallback mesh – bez něj by season_auto timelapse pekl texturu každý snímek, což odhalil stávající test přestaveb); počítadlo `fallback_moon_regens` + testy (stejný okamžik/+20 min = 0, +3 h = 1; první pečení v sondě 14 ms vč. dekomprese). Alfa textury je 1 uvnitř kotouče ⇒ žádné prosvítání. Slunce fallback = statická radiální textura, teplo přes albedo tint. Rozpočet: +≤2 draw cally (soupis `visible_body_count()`), žádné dynamické světlo navíc.
- **II-E měsíční odlesk:** analytický shader `scripts/view3d/moon_glint.gdshader` na dvojčatech lesklých vodních ploch (`world_view._surface_water` vytváří overlay mesh o 1,5 mm výše, stejný tvar; loďka i molo jej kryjou hloubkou – loďka ověřena na snímku `lake_glint_full`). Reflexe pohledu o normále narušené dvěma cestujícími vlnovými součty × skutečný směr Měsíce: úzký jiskřivý pruh (pow 240) + širší lesk (pow 64); síla ze zákona `AstronomicalSky.moon_glint_strength` (0 pod obzorem a ve dne, dle fáze/výšky, v mlze 0, v dešti stopa, ve sněžení tlumený, na zamrzlé hladině v zimě jen matný široký lesk). Vypnutý = overlay uzly skryté (0 draw callů); zapnutý jen v noci/večeru s Měsícem nad obzorem. **Fallback (standard/powerVR): bez odlesku** (texturovaný pruh by chtěl přegenerování per fázi; rozhodnuto pro 0 ms). 2D odlesk vynechán (kresba jezera je mimo tuto vrstvu a levný společný prvek by stejně potřeboval stav Měsíce v `atmosphere.gd`, které patří II-C). Bez SSR/odrazových kamer.
- **II-D3D teplá světla v noci:** jen materiály a stávající světla, bez změny `_sync_environment`, den/večer beze změny (ověřeno pixelově na `village_day` – vizuálně totožná okna; večer se liší jen šum hvězd mezi běhy): hlavy lamp teplejší/jasnější (`lamp_lighting.head_color`, HDR 1,30/1,02/0,62), kaluže světla 0,16→0,26 (`lamp_pool`), existující spoty 0,65→0,85, zapečené pole statických lamp 1,0→1,3 (`static_lamp_light.lit_energy`), vánoční světla 1,6→2,0 v noci. **Okna domů** nově jako jedna dávka MultiMesh přes celou mapu (`scenery._window_transforms` → `world_view._build_window_batch`, +1 draw call místo balení do domů): den/večer původní sklo `86b8c1` normálně stínovaná, v noci teplý jantar 1,30/0,92/0,44 unshaded; přepnutí jednorázově při přechodu fáze (`_sync_night_windows`). Světla vláčků/aut už byla unshaded jasná, ponechána.
- **Testy:** `tests/astronomy_checks.gd` rozšířena o tělesa (směry = SunMoon, k/χ−q z produkčních funkcí, pod obzorem skryté, klasická obloha = nic, throttle vzorkování i přegenerování fallbacku, počty kotoučů, styly A/B/C, `moon_style` preference/CLI/dict), odlesk (vypnutý pod obzorem/ve dne/v mlze, tlumený deštěm/sněhem/ledem, živý stav z efemerid, standard renderer = 0) a noční světla (legacy hodnoty dne/večera přesně, noční teplejší). Sada `view` procházela opakovaně po každé etapě (před integrací 6880 kontrol, 0 selhání). **Po integraci s II-C a II-F a opravách review:** `view` PASS **7013 kontrol** a `advanced_play` PASS **765 kontrol** (včetně cyklování stylu Měsíce v panelu a GraphicsSettings round-tripu); profil `UI` běžený sekvenčně (1 worker) PASS **8275 kontrol** (`world_input` 292, `building` 970, `view` 7013); závěrečné `Full` (2 workery) PASS **12524 kontrol, 0 selhaných sad** (včetně `building`). Selhání `building` („Footpaths laid beside an existing road survive a save and a reload“) z běhu před integrací se **stejně projevilo na čisté výchozí větvi `4f1f777` ve worktree při souběžném zatížení**, zatímco sekvenční `UI` i `Full` po integraci procházejí – jde o nestabilitu při souběžném zatížení stroje, ne o regresi této větve (persistenci tato větev nemění). Sezónní test přestaveb je navíc časově citlivý (při zátěži kolísá počet přestaveb 6–8), samostatně prochází.
- **PC měření Noc (před/po na finálním kódu):** `hitch_gameplay`, fixture `regular`, reálný čas, FrameGuard off, uncapped, `-HitchNoProbes`, 60 s pohled near+cab, `-SkyBenchPhase night`: astronomická obloha near **7,45/9,38 ms** (mean/P95), cab **14,63/26,45 ms**, draw calls 585,8 / 416,9; opakovaný běh near 11,80/23,55, cab 9,25/15,61, draw 586,3 / 411,0; klasická obloha near 21,37/34,97, cab 20,85/26,60, draw 576,8 / 417,2. Rozptyl běhů na tomto stroji je větší než měřený přírůstek; spolehlivý je počet draw callů: near +9 (hvězdy + kotouče + viditelné overlaye vody; dávka oken je v obou režimech) a cab ±0. Tablet se neměřil (samostatný pozdější krok dle zadání).
- **Rendery** (`tools/astronomical_sky_capture.gd`, `model_lod_enabled = true`, výstup `%TEMP%\vlacky-asky2-b\`, předlohy vesnice před II-D3D v `before-d3d\`): 6 fází Měsíce, varianty A/B/C, Měsíc ve dne, východ/západ Slunce, shader vs fallback, déšť/mlha/sníh (kotouč utlumený), noční jezero s odleskem (úplněk i zamrzlé), hustá vesnice v noci před/po (overview + kabina) a táž vesnice ve dne/večer ke kontrole zachování. Po integraci s II-C/II-F přibyly `morning_sun` a `morning_moon` přes `day_auto` (vzorek `phase=morning`, `morning_moon` Měsíc v +9,8° a `moon_light=0,268` ze vzorku) a automatický pár `auto_evening` → `auto_night` (vzorek evening blend 0,81 při výšce Slunce −3,4° padající, pak night; log capture8). Capture pro ruční snímky čistí II-C manuální kotvu času (`_snap_sky`), jinak by přebila vlastní datum snímku vzorkem z herního data.
- **Integrace s II-C (sloučeno `2beb08b`, konflikty vyřešeny se zachováním obou stran):** `AstronomicalSky` bere živý vzorek z `WorldState.day_light_sample` – jas těles = `1 − twilight_factor`, měsíční světlo přes `set_moon_light(sample.moon_light)`; zdroj bez vzorku drží fázový fallback výše. Aktualizace těles je gated na novou `day_light_revision`, JD mimo navzorkovaný bracket, pohyb středu sféry, změnu počasí nebo změnu jasu > 0,001 (efemeridy dál nejvýš co 0,25 s herního času) – klidné snímky tělesa vůbec nepočítají a nealokují. Teplá světla klíčují na vzorek: okna teplá v Ránu i Noci podle fáze vzorku (`world_view._windows_warm`), lampy/stanice přes `WorldState.lights_on`, který `Main` aktualizuje ze vzorku; Den a Večer drží legacy hodnoty přesně.
- **Odlesk po integraci:** všechny vodní plochy kreslí **jeden sloučený mesh** (`world_view._build_glint_mesh`, +1 draw call zapnutý / 0 vypnutý místo overlaye na plochu); uniformy se nahrávají jen při změně stavu a síla jde ze zákona napájeného vzorkem (`moon_light`). `world_view._sync_moon_glint` běží z environment syncu a při vypnutém stavu jen skrývá uzel.
- **Draw cally před/po integraci (PC, `hitch_gameplay` regular, 15 s, near/cab):** Den 573,6/275,9 → 573,5/275,1; Noc s Měsícem 582,8/477,6 → 577,7/466,6; Noc bez Měsíce 576,8/457,5 → 576,6/464,9. Původních +9 v noci (near, měření před integrací) se skládalo z hvězdné sféry, obou kotoučů a **jednoho overlaye odlesku na každou viditelnou vodní plochu**; sloučením odlesku do jednoho meshe noční přírůstek proti klasické obloze klesl na jednotky draw callů (rozpočet Etapy II +2 až +3 v noci je tak splněn v rámci variability měření). Dávka oken (+1 MultiMesh) nahradila dřívější balení oken do domů, takže čistý přírůstek nepřináší. Cab čísla mezi běhy kolísají podle ujeté vzdálenosti.
- **Opravy z review (Codex Sol):** na standardní (PowerVR) cestě nevzniká žádný nový ShaderMaterial Etapy II – horizont je na obou cestách lit `StandardMaterial3D` prstenec 0.38.0 s gradientem v materiálové textuře 1×512 bez mipmap (změna světla přepisuje jen texturu, mesh se staví jen při změně desky; viz §11 – původně hlášený 41% rozdíl pod horizontem byl bisekcí přiřazen k unshaded shaderu prstence `84c649c`, ne k II-C), odlesk se nesbírá ani nestaví (test chodí strom čerstvého světa s vynuceným `standard`). Teplá okna jdou podle intenzity ze vzorku (`lights_on` × váha rána/noci, dokud II-C nepřidá vlastní klíč), zápisy uniform kotoučů a hvězd mají cache podle hodnoty (transformace kamery běží dál, parametry se přepisují jen při změně; počítadlo `uniform_writes`), fallback textura Měsíce se peče i po změně stylu a natočení mapy, masky stínů drží obě sady současně s počítadly a test na skutečném automatickém dni, a licenční oznámení MIT + kredit NASA SVS jsou součástí distribuce jako `data/astronomy/THIRD_PARTY_NOTICES.txt` v `include_filter` všech presetů (ověřeno v PCK Android presetu).
- **Otevřená rizika:** srpek u varianty B je v herním rozlišení jen 1–2 px (volba B/C je na uživateli). Molo (`pier`) vizuálně nezachyceno (jen hloubková logika + loďka na snímku). Poloha povrchové mapy ignoruje libraci (≤ ~8°, při malém kotouči neviditelné) a její osa je stylizovaná podle nebeského severu – srpek je geometricky přesný, poziční úhel skutečné osy Měsíce se nepřidává (review P3, zdokumentováno i v `moon_disc.gdshader`). Tablet neměřen (samostatný pozdější krok dle zadání); cab draw cally jsou při jízdě variabilní.
---

## 10. II-F – uživatelské ovládání denní fáze a pokročilé nastavení oblohy (hotovo)

Implementováno podle kontraktu §6 na větvi z tipu `2beb08b`. Logika času a světla II-C se nemění (§8); II-F jen přidává ovládání nad jejím API.

- **Jednoduché ovládání (menu Prostředí, třetí řádek „Světlo ve scéně“):** Ráno, Den, Večer, Noc a Automaticky. Ikony: Ráno = půlkruh Slunce nad obzorem s paprsky a šipkou nahoru, Automaticky = malé Slunce/Měsíc v kruhové šipce (`scripts/ui/icons.gd: draw_morning/draw_day_auto`, kreslené kódem jako sezónní ikony v liště; záměrně bez texturových konstant, aby držela kontrola katalogu ikon v `view_test`), Den = Slunce, Večer = Slunce/Měsíc, Noc = Měsíc; popisky Ráno/Den/Večer/Noc/Auto (jako sezónní Auto). Přepínač klasické/astronomické oblohy se z řádku přestěhoval do pokročilého panelu (akce `SKY_MODE` a signál zůstávají pro API/`activate`).
- **Rozhodnutí uživatele (2026-12-13): varianta A — pět tlačítek v jedné řadě — je výchozí a jediná.** Původně připravená varianta B (čtyři fáze + široký samostatný přepínač Automaticky pod nimi, CLI `--day-controls=a|b`) byla po prohlédnutí screenshotů odstraněna včetně kódu, testů a přepínače; žádná mrtvá větev nezůstává. Řada pěti tlačítek má stejný tvar jako roční období + Auto, panel zůstává třířádkový a na úzkém displeji (320×360 v testu) těsný jako dosud.
- **Stavy a historie:** ruční fáze je plně zvýrazněná; v automatu je plně zvýrazněné Automaticky a aktuální fáze jen jemně (`ToolButton.soft_selected`, tenký rámeček na půl cesty k plnému zvýraznění). Ťuknutí na fázi (`day_phase_requested` → `Main._set_day_phase`) automat vždy vypne; Automaticky (`day_auto_requested` → `Main.set_day_auto` bez minut = naposledy zvolená délka, výchozí 20) je jeden krok Zpět/Znovu jako každá volba hráče — automatický průběh sám historie nezakládá (II-C, test v `advanced_play`). Vedlejší nález: Zpět/Znovu zavírá otevřené menu (stávající chování, test prostředí po Zpět znovu otevírá).
- **Pokročilý panel „Obloha“:** nový modální `scripts/sky_settings_panel.gd` (CanvasLayer 30, kreslení a vstup jako panel Zvuk), otevření z nabídky ☰ → řada *Pro rodiče* → tlačítko Obloha (`Action.SKY_SETTINGS`). Umístění v rodičovské řadě je záměr: přidání vlastního oddílu by panel ☰ prodloužilo o řádek a tlačítko Aktualizace by na výšce 720 spadlo pod viditelnou oblast (odhalily testy `update_checks`); v rodičovské řadě (zalamuje se 3+2 jako předtím) výška menu zůstává stejná. Funguje ve 2D i 3D (v 3D blokuje kameru přes `ViewMode.input_blocker` nastavený v `Main.set_view_mode`, dotyk řeší panel jako Zvuk) a na dotyk (posuv prstem, kolečko, Escape zavírá). Obsah: stavový blok (datum a místní čas, východ a západ Slunce, osvětlený podíl Měsíce v %, poloha), astronomická/klasická obloha, stylizace hvězd (Jemná/Malebná/Výrazná), blikání, tlačítko stylu Měsíce (níže), automatický běh a délka dne 10/20/40/60 min, pauza času oblohy, sezónní délka dne, zdroj času (Herní/Skutečný/Vlastní s krokováním ±1 den přes kalendář, ±1 měsíc s ořezem dne, ±1 hodina), zeměpisná poloha (předvolby Střední Evropa 49° s. š. 16° v. d. / Rovník / Severní Norsko 69,6° s. š. / Jižní polokoule 35° j. š. a kroky ±1° šířky se sevřením na pólech a ±1° délky s přetečením přes ±180°) a vývojová řada Etapy I (období, níže). **Rozhodnutím uživatele panel neobsahuje tlačítka denních fází** — fázi ovládá jen menu Prostředí — **ani noční hodinu** (níže).
- **Ukládání:** preference panelu mění `sky_state` a přes `Main._apply_sky_preference` jdou do `GraphicsSettings [sky]` jako dosud (beze změny formátu), zároveň se zahodí cache událostí Slunce a přesampluje světlo; fáze, automat a jeho minuty a období jdou přes API II-C/svět jako kroky historie. Stavový řádek počítá `Main.sky_panel_status` z hodin II-C (JD + civilní offset; východ/západ z cachovaných `clock_events`, polární den/noc = „—“; Měsíc z `SunMoon.moon_state` `illuminated_fraction`).
- **Styl Měsíce (`moon_style`, II-B):** tlačítko je bezpečné i bez pole — panel existenci pole ověřuje přes `get_property_list` (`_has_moon_style`), bez něj jen ukáže hlášku a nic nenastavuje. **Po sloučení II-B hotovo:** `MOON_STYLE_CANDIDATES = ["A", "B", "C"]` (`SkyState.MOON_STYLES`, popisky realistická/stylizovaná/výrazná), cyklování ukládá přes `preference_changed` → `Main._apply_sky_preference` → `GraphicsSettings.save_sky(sky_state.to_dict())`; `moon_style` je v `to_dict/from_dict` i v klíčích `GraphicsSettings.sky_defaults` (default B), takže volba přežije restart.
- **3D panel Prostředí (doplnění na přání uživatele):** hvězdičkový panel Etapy I je odstraněn celý (kód i tlačítka) a nahrazen stále viditelným tlačítkem Prostředí vpravo nahoře ve 3D (nadhled i kabina, každá fáze dne, klasická i astronomická obloha). Otevírá kompaktní panel se dvěma řadami stejnými jako 2D menu Prostředí (fáze + Automaticky, období + Auto), kreslenými vlastními tlačítky lišty (`Toolbar.ToolButton`), takže ikony a plné/jemné zvýraznění sedí přesně; volání jdou přes stejné `Main` API (`_set_day_phase`, `set_day_auto`, `_set_season`, `_set_season_auto`), kroky Zpět/Znovu shodné s 2D. Panel se zavírá opětovným ťuknutím na tlačítko, ťuknutím mimo něj (konzumováno celé, za kameru nepropadne; ťuk na herní lištu panel jen zavře a zůstane liště), Escape zastaví nejdřív panel a teprve další Escape jde do mapy; kolečko nad tlačítkem/panelem kameru nezoomuje (`_blocked`), kamera jízdy a výběr vozidla mají přednost (`_toggle_cab_picker` panel zavírá a naopak). Zbylé volby hvězdičkového panelu (pauza času oblohy, stylizace hvězd, blikání, klasická/astronomická obloha) už pokrývá pokročilý panel Obloha, nic nepřibylo navíc. Noční hodina Etapy I po II-C opravdu nebyla funkční: `night_hour` používá jen větev bez hodin (`clock_mode == ""` v `SkyTime`, plus režim `real_date_game_time`, který hra nepoužívá), zatímco `Main` v běhu vždy nastaví `clock_mode` manual/auto a resolved JD jde přes kotvu fáze/automatické mapování, takže změna `night_hour` oblohu nepohne (§6.2: ruční fáze má přednost před hodinou zdroje). Pole `night_hour` v `SkyState` a preferencích zůstává pro kompatibilitu formátu a případný návrat legacy větve.
- **Vztah k `season_auto`:** nezávislé cykly. `season_auto` (tlačítka období v Prostředí) posouvá datum uvnitř okna období a zdroj „herní“ z něj odvozuje datum; automatický den běží nad tím plynule dál a vzájemně se neruší (test II-C v `view` to kryje dál). Ruční volba období v panelu (jako v Prostředí) `season_auto` vypne stávajícím chováním `_set_season`; volba fáze/automatu `season_auto` nedotýká.
- **Opravená chyba II-C (minimální, s testem):** pauza času oblohy (`time_paused`, panel Etapy I i nový panel) v automatu nezastavovala `day_progress` — JD zamrzl, ale průběh běžel dál a po puštění skočil. `Main._advance_day_clock` teď v pauze oblohy vrací hned (manuální větev už zastavovala uvnitř `advance_manual_clock`); kryto v `view_test` (auto i manuál) a v `advanced_play` (panelová pauza).
- **Testy:** `advanced_play_test.gd` — `_day_controls` (dotyk na každou fázi a Automaticky, plné vs. jemné zvýraznění, Zpět/Znovu kolem automatu, 0 kroků historie za automatický průběh, těsné usazení na 320×360) a `_sky_panel_checks` (otevření z ☰, skutečný dotyk na panelu, všechny ovládací cíle včetně vlastního data, předvoleb, sevření na pólu, pauzy, absence fází i noční hodiny v panelu, uložení preferencí do dočasného `GraphicsSettings` souboru, neškodné tlačítko Měsíce bez II-B); `view_test.gd` — pauza oblohy v obou režimech hodin a `_sky_panel_3d_checks` (panel ve 3D). 3D panel kryje `_env_panel_3d_checks` v `view_test` (viditelnost v kabině i nadhledu každé fáze, dotyk na každou fázi a na období Zima/Jaro/Auto ve 3D, jemné zvýraznění v automatu, Zpět/Znovu, ťuk mimo panel beze změny kamery, kolečko bez zoomu, rozměry 2400×1080/2000×1200/1280×720 a stav po návratu do 2D včetně zvýraznění v 2D menu). Profil `UI` (world_input 292 + building 970 + view 6918 = **8180 kontrol, 0 selhání**) i závěrečný profil `Full` (**12 428 kontrol, 0 selhání**, 14 sad, `-Jobs 2`) procházejí; limit sady view v `tests/run.ps1` je kvůli přestavbám sezón v nových kontrolách 150 s. Při bězích pod zatížením paralelních worktree časovací guard Slunce/Měsíce v sadě view hlásil 254–359 µs proti limitu 250 µs (nedotčený kód II-A, v klidu 88–161 µs). Screenshoty řady pěti tlačítek (Den/Noc/automat) a panelu na 2400×1080 a 2000×1200: `%TEMP%\vlacky-asky2-f\phone-*.png`, `tablet-*.png` (`--sky-ui-screenshot=` v `advanced_play_test`) a 3D panelu (nadhled/kabina v Noci i Dni) `phone3d-*.png`, `tablet3d-*.png` (`--sky-ui-3d-screenshot=` ve `view_test`).

---

## 11. Etapa II – souhrn výsledků, měření a review (vedoucí, 2026-12-13)

Integrační větev `experiment/astronomical-sky-ii` nad `a514c18` (0.38.0). Sloučeno do ní: II-A (§7), II-D2D, II-C (§8), II-B/E/D3D (§9), II-F (§10), opravy review, měření A7 a G73. Main, verze ani tag se nemění, dokud uživatel neposoudí vzhled.

- **Horizont (konečný stav, nahrazuje popis prstence v §8):** na obou cestách rendereru je to lit `StandardMaterial3D` prstenec jako v 0.38.0. Gradient nese materiálová textura 1×512 bez mipmap. Změna světla přepisuje jen texturu, při posunu konců nad 0,004; mesh se staví jen při změně obdélníku desky. Na standardní (PowerVR) cestě nevzniká žádný vlastní shader horizontu.
  - Původní unshaded shader prstence (`84c649c`) způsoboval šev na hraně desky a 41 % rozdílných pixelů Dne pod horizontem; příčinu našla bisekce.
  - Stav proti `a514c18`, podíl pixelů pod horizontem s rozdílem > 3/255: po první opravě Den 0,69 % a Večer 0,67 %; po opravě review (`texture_repeat` vypnuté, jeden `Image` + `ImageTexture.update()`, klíč cache se všemi vstupy) **Den 0,014 % a Večer 0,013 %**. Plná pixelová shoda není možná: 0.38.0 interpolovala hotové barvy vrcholů, textura přepočítává podíl barvy a světla mezi stanicemi (známé omezení).
  - 2D Den je bitově shodný. 2D Večer se liší v 1,9 % pixelů (> 8/255): záměrně světlejší zdi a teplá okna z II-C, k posouzení uživatelem.
- **Okna:** `world_view._windows_intensity` čte `window_warmth` ze vzorku `DayLight` × váha rána a noci; ruční Večer drží sklo 0.38.0. Dřív se četl neexistující klíč `window_intensity`. Reverzní ověření: bez opravy sada view selže.
- **Testy:** na `0ad7772` Full PASS 12 606 kontrol; na `a8a2d19` Play PASS 3289 a view PASS 7138; na stromu `061d15a` (shodný se stromem pracovníka) Full PASS **12 657 kontrol, 0 selhaných sad**, view 7146, Saving 518.
- **Galaxy Tab A7 (A = `a514c18`, B = `aae78df`, ABBA, reálný provoz; `work/benchmarks/astronomical-sky-ii-a7-2026-12-13.json`):**

  | Scénář | Δ mean / Δ P95 (ms) | Δ draw cally |
  |---|---|---|
  | Noc near, úplněk | −0,57 / −0,57 | +1,9 |
  | Noc kabina, úplněk | −0,07 / +0,13 | +2,7 |
  | 2D mapa, Noc | +0,44 / +0,49 | +2,1 |
  | Den near | −0,39 / +0,03 | +3 |
  | Večer near | −0,49 / −0,52 | +2 |
  | Noc near, nov | −1,12 / −1,27 | −33 |
  | Mlha kabina, Noc | −0,82 / −0,80 | — |
  | Stress near, Noc | +0,27 / +0,72 | — |

  - Rozpočet +1–2 ms je splněný.
  - Mlha v kabině má P95 43,4 / 42,6 ms a stress 42,0 / 42,7 ms v obou revizích. Limit 40 ms tyto scény překračují už v 0.38.0, takže nejde o regresi Etapy II.
  - Automatické přechody fází: žádný snímek nad 50 ms. Desetiminutový běh automatu má P95 25,24 ms.
  - Varianta `standard` na Adrenu má P95 25,77 ms. Teplota tabletu 25 → 30,5 °C.
  - Pokles o 33 draw callů za novu zůstává nevysvětlený (pravděpodobně skrytý kotouč a odlesk spolu s jiným řazením dávek); není to riziko.
  - **Přeměření po opravách review** (`a8a2d19` proti `a514c18`, stress, Noc za úplňku, ABBA; `work/benchmarks/astronomical-sky-ii-a7-final-2026-12-13.json`):
    - zblízka: průměr +0,05 ms, P95 +0,29 ms (42,04 → 42,32), +2 draw cally;
    - kabina: průměr +0,60 ms, P95 +1,36 ms (42,67 → 44,02), +2 draw cally;
    - automatický přechod Večer → Noc: P95 26,87 ms, kolem přechodu žádný snímek nad 45 ms.
    - Třetí kolo oprav (`061d15a`) mění jen časovou logiku a nástroje; nepřeměřováno.
- **Moto G73 (`aae78df`; `work/benchmarks/astronomical-sky-ii-g73-2026-12-13.json`):**
  - Skutečný PowerVR fallback ověřen: Měsíc i Slunce zachycené z kabiny, bez chyb v logu.
  - Noc near ABBA má P95 ≈ 19,1–20,0 ms.
  - Noc v kabině má celkové P95 ≈ 36 ms v obou revizích (špička zahřívání při vstupu do kabiny); ustálený stav ≈ 32,1–32,8 ms.
  - Nejhorší snímek automatického přechodu 44,4 ms.
- **Review (Codex Sol 6.2 Medium, jen čtení):**
  - První kolo na `aae78df`: „Schválit po opravě“, s pěti nálezy P1, osmi P2 a čtyřmi P3; všechny opraveny (souhrn v §8–§9).
  - Druhé kolo na `0ad7772`: „Schválit po opravě“. Nové P1: oběh automatického dne se `season_auto` vracel JD dozadu; capture nástroje měnily datum za pauzy, kdy je čas zmrazený. P2: gradient horizontu (opakování textury, neúplný klíč cache, nové alokace), čerstvost výstupů capture, test stínových masek, kontrola počasí v runneru, alokace za snímek, jednorázový skok hodin a throttle, změna stylu Měsíce v throttlu, DST offset panelu. P3: skok jasu oken. Opraveno ve dvou paralelních vláknech (`85af054`, `39cff25`), k tomu dvě opravy alfy `DayLight` od vedoucího (`4d99d7e`, `a8a2d19`).
  - Třetí kolo na `a8a2d19`: „Schválit po opravě“. P1: oběh dne zveřejnil nový progress dřív než hranice nového data (až 250 ms se obloha vracela skoro o den); kumulativní posun data mimo období. P2: dílčí běhy capture runneru, snap fallbacku hvězd, líné okno v `_auto_day_jd`. Opraveno v `061d15a`. Pravidlo vedoucího pro souběh automatického dne a období: datum nového cyklu = max(sezónní datum, předchozí datum + 1 den); sezónní datum běží v produkci nejméně 45 dní za 10minutový cyklus, odchylka je tedy nejvýš 1 den a nehromadí se.
  - Čtvrté kolo na `061d15a`: „Schválit po opravě“. Atomický oběh dne potvrzen. P1: druhý oběh mohl vrátit oblohu až o dva dny, protože první pravidlo vedoucího bralo datum z minulého oběhu místo data skutečně použitého na konci cyklu. Opravené pravidlo: `used = max(sezónní datum, cycle_floor)` platí mezi oběhy i při oběhu, při oběhu `cycle_floor = used + 1 den` a reset při změně zdroje sezónního data. P2: reset po vypnutí `season_auto` a Zpět/Znovu; galerie capture. Opraveno v `50b6539`.
  - Páté kolo na `50b6539`: „Schválit po opravě“. P1: floor se uplatňoval i pro zdroje Skutečný a Vlastní, nově platí jen pro herní zdroj data. P2: Zpět/Znovu vzorkovalo před resetem flooru. P1 v nástroji: galerie mazala celé `images/`. Opraveno v `e2751c0`. Šesté (ověřovací) kolo: všechny tři nálezy vyřešené; jediná nová regrese P1 (hybridní režim `real_date_game_time`, dostupný jen z CLI, přestal při oběhu posouvat datum) opravena vedoucím v jednom řádku s testem a reverzním ověřením; zbylý P3 je mezi známými omezeními.
- **Otevřené body k vizuálnímu posouzení uživatelem:**
  - Srpek je i ve stylu C jen několik px.
  - Okna kabiny jsou v noci velké ploché žluté plochy.
  - Loďka v zimě stojí na ledu.
  - Vzdálené koleje jsou na nočním přehledu hůř čitelné.
  - 2D Večer má světlejší zdi.
- **Známá omezení (vědomě ponechaná):**
  - Zdroj `real` počítá budoucí události téhož dne za přechodem DST s aktuálním systémovým offsetem, protože Godot zná jen aktuální bias. EU pravidlo herního zdroje je přesné.
  - Teplá okna mají na konci automatického přechodu (0,95 → 1,0) malý skok jasu: stínované sklo s emisí se mění na nestínovaný jantar. Ruční Den, Večer a Noc mají přesně původní materiály.
  - Změna sezónního data uvnitř cyklu přepne události dne až při dalším periodickém vzorku (do 250 ms).
  - První změna nesouvisející preference oblohy po spuštění může jednou resetovat `cycle_floor` (klíč zdroje času začíná prázdný). Datum se tím vrátí nejvýš o 1 den k sezónnímu datu (review P3).
- **Známé předexistující riziko API:** `Main._begin_feature` se STATION padá na indexu mimo rozsah (funkce `scripts/main.gd:4925`, na revizi `a514c18` řádek 4770). Mimo rozsah Etapy II, jen nahlášeno.
- **Doporučení pro Etapu III (Deep Sky):**
  - Navázat na `SkyTime` (jediný zdroj JD) a na `day_light_sample.star_visibility` / `twilight_factor`. Mléčnou dráhu kreslit jako jednu texturovanou sféru se stejným hloubkovým pořadím jako hvězdy, aby ji Měsíc a terén přirozeně kryly.
  - Fallback bez shaderu udělat statickou texturou s throttlem jako u fallbacku Měsíce.
  - Rozpočet: +1 draw call a 0 ms CPU za snímek.
  - Měřit na A7 v Noci za novu, která má nejvíc hvězd.
  - Před zahájením nejdřív rozhodnout o vzhledu Etapy II.

## 12. Finální stabilizace a vydání 0.39.0 (vedoucí, 2026-12-14)

Výchozí revize `318e79a` (přijatý rozsah). Pracovník Muse Ember 1.1 Max ve dvou vláknech (čas, výtvarné doladění), nezávislé review Sol 6.2 Medium (Codex, jen čtení), vedoucí Claude Opus 5.5.

- **Výtvarné doladění:**
  - **Měsíc:** poloha, fáze a natočení beze změny. Tmavá část kotouče bere barvu oblohy v daném místě (v noci ×0,94, ve dne 1,0) se slabým popelavým svitem a jemným okrajem; zmizel vzhled „černé tečky“ při novu a úzkém srpku. Krytí kotouče je oddělené od útlumu barvy, takže hvězdy za Měsícem neprosvítají ani za soumraku či v mlze (shader i fallback). Fallback bez shaderu tónuje jen osvětlenou část, materiál je bílý.
  - **Styl Měsíce:** A realistický (1×), B stylizovaný (2×), C výrazný (4,375×, dřív 3,5×). **Výchozí je C:** srpek je i na telefonu čitelný (jasné jádro srpku na telefonu ~27 px, na tabletu ~35 px proti 3–4 px u B); A a B zůstávají v ☰ → Obloha.
  - **Noční krajina:** minimum ambientu `k = 0,54 + 1,12·e − 0,33·e²` (dřív `0,45 + 0,88·e`) zlepšuje čitelnost vzdálených kolejí a silnic za novu; studená modrá noc, kontrast teplých světel a rozdíl nov/úplněk zůstávají; Den a Večer beze změny (3D Den 0 px rozdílu, Večer 1 px).
  - **Okna:** jeden stínovaný materiál s emisí a tmavou texturou s příčkou a gradientem místo velkých plochých žlutých ploch; přechod Den → teplá okna je spojitý (útlum difuze, emise i kontrast příčky v jedné křivce, žádné černé okno za soumraku). Textury 21 stupňů se počítají na `WorkerThreadPool` při stavbě 3D, za běhu se jen přepíná reference. Ruční Den a Večer mají přesně sklo 0.38.0.
  - **2D Večer:** dokončené stavby a stanice se při potvrzení přesunou z náhledové vrstvy pod noční závoj (oprava nezamýšlené regrese, 2D Večer je teď bitově shodný s 0.38.0).
  - Loďky na zamrzlém jezeře beze změny (podle zadání).
  - Before/after archy: `%TEMP%\vlacky-asky2-polish\sheets\`, `pair-phone\`, `pair-tablet\`, `pair-modes\`, `after2\`, `after3\` (stejná kamera).
- **Čas a DST:**
  - Časy událostí v panelu Obloha používají offset platný v okamžiku události (EU pravidlo pro středoevropské pásmo u zdrojů Herní, Skutečný i Vlastní; 23h/25h civilní okna i pro Skutečný a hybrid). Vlastní čas s explicitním offsetem zůstává pevný; bez něj se zadaný místní čas převádí stejným pravidlem, jakým se zobrazuje.
  - Vypnutí automatu nebo ťuknutí na fázi zachová okamžik (JD) i mimo ruční okno a Zpět vrací přesný průběh i datum (i se sezónní délkou dne).
  - Události sousedních dní se předpočítávají na workeru o dva dny dopředu, takže plynoucí sezónní datum s automatickými obdobími nezpůsobuje pravidelné záseky na hlavním vlákně.
- **Galaxy Tab A7, finální revize (`dd4b5aa`, běžný provoz, vozidla jedou; `work/benchmarks/astronomical-sky-ii-a7-release-2026-12-14.json`):**
  - Noc za úplňku: zblízka P95 26,6 ms (průměr 24,2), kabina P95 33,5 ms (26,4).
  - Noc za novu: zblízka P95 25,4 ms (23,4), kabina P95 32,3 ms (25,6). Rozpočet 40 ms splněn s rezervou.
  - Automatický den + automatická období (tempo 5 min), přechod Večer → Noc: P95 27,1 ms, 2 snímky nad 45 ms, max 58 ms.
  - Bez prefetche o dva dny vznikal každé ~3,2 s snímek 40–62 ms (posun sezónního data, synchronní `sun_events`); opraveno.
  - Změna ročního období: zásek 1,4–1,9 s v 0.38.0 i 0.39.0 (ABBA s dočasným APK `a514c18` + `-SeasonAutoSeconds`), zima v 0.39.0 delší o ~170 ms.
  - Kontrola na revizi `f468810` (kód 0.39.0): úplněk zblízka P95 26,4 ms, kabina 32,9 ms; nov 25,9 / 31,9 ms; automatický den + období 27,0 ms; žádné chyby skriptů.
  - Moto G73 nebyl při stabilizaci připojený; PowerVR fallback je fyzicky ověřený na `aae78df` (§11), stabilizační změny fallbacku (barva tmavé části, krytí, `ImageTexture.update()`) ověřeny jen na PC.
- **Review Sol (kola 7–13, cílená):** nálezy postupně opraveny. Mimo jiné: P1 skok z hluboké noci do večera při vypnutí automatu, P1 posun data při Zpět, P2 DST u vlastního offsetu a cache oken, P2 prosvítání hvězd, P2 skok jasu oken, P2 adopce 2D v každém snímku, P2 výroba textur oken za běhu, P2 synchronní výpočet událostí. Jeden pokus (odložené zveřejnění data) zavedl nové chyby a byl nahrazen jednodušší variantou.
- **Známá omezení (nevadí vydání):**
  - Mimo středoevropské pásmo zdroj Skutečný používá aktuální systémový offset i pro události za přechodem DST (Godot nezná historický offset jiných pásem).
  - Změna ročního období ve 3D zasekne obraz na 1,3–1,9 s na A7 (přestavba světa). Existuje už v 0.38.0, zima je v 0.39.0 delší o ~170 ms.
  - Srpek ve stylu A a B je na telefonu jen pár pixelů.
  - Ruční okamžik po uložení a načtení se obnovuje z `day_progress` (kotva fáze), ne z přesného JD.
  - `Main._begin_feature` se Stanicí přes přímé API (viz PLAN, Známé chyby).

## 13. Etapa III – Deep Sky (vydáno ve verzi 0.40.0)

Akceptovaná experimentální větev `experiment/astronomical-sky-iii` (`6c304a8`, nad `7f42449`) byla čistě sloučena do `main` (`48d99de` nad `4688c01`, `0.39.1`; jediný konflikt v `CHANGELOG.md`, nulový zásah do produkčního kódu) a připravena k vydání ve verzi **`0.40.0`**. `WorldStore.VERSION := 43` zůstává beze změny — veškeré nové nastavení je jen preference zařízení.

### 13.1 Souhrn III-A až III-E

- **III-A – Mléčná dráha (`milky_way_layer.gd`, `milky_way.gdshader`, `data/astronomy/milky_way.png` + `MILKY_WAY_MANIFEST.json`):** pás ve skutečné galaktické orientaci z NASA SVS 4851 Deep Star Maps 2020, čistě galaktická vrstva `milkyway_2020_4k_gal.exr` (4096×2048, jen vstupní EXR, nešíří se). Odvozená textura 2048×1024 (sRGB PNG 869 239 B) vznikla cyklicky zabaleným downscalem; srovnání kandidátů: 1024×512 (PNG 246 482 B, ETC2 teoreticky 349 526 B), **2048×1024 (PNG 869 239 B, ETC2 teoreticky 1 398 102 B — zvoleno)**, 4096×2048 (PNG 2 750 501 B, ETC2 teoreticky 5 592 406 B). Výtvarné doladění v `tools/astronomy/build_milky_way.py`: potlačení špiček a zrnitosti (Gaussovy filtry se zachováním prachových pruhů v řádu stupňů), odečtení pozadí a zeměpisná obálka k přesné nule na |b| ≥ 48° (s okny pro LMC/SMC), klidná filmová expozice `1−exp(−1,3·L)` s částečnou desaturací proti přepalu jádra; mesh pásu končí na |b| = 55° a shader i fallback hrany stírají taperem 46–54°, takže hrana nikdy nekreslí krok. Tři varianty A/B/C (slabší/střední/silnější) sledují preset hvězd (`subtle`/`storybook`/`vivid`), explicitní `milky_way_style` je přebíjí jen pro rendery a CLI.
- **III-B – Planety, model (`scripts/astronomy/planets.gd`):** heliocentrické polohy Mercury–Neptune z ořezané trigonometrické řady VSOP87 převzaté z Astronomy Engine (MIT) s korekcí světelného času a vizuální magnitudy portem `VisualMagnitude` (Mallama & Hilton 2018, u Saturnu včetně náklonu prstence). Pět jasných planet (Merkur, Venuše, Mars, Jupiter, Saturn) se počítá pro každý okamžik; Uran a Neptun jen na vyžádání. Naměřené maximum chyby proti JPL Horizons DE441 je ≤ 0,0091° v poloze a ≤ 0,182 mag v jasnosti (akceptační tolerance v kódu ≤ 0,10° a ≤ 0,20 mag, Saturn ≤ 0,30 mag); reference drží `tests/planet_checks.gd` proti `tools/astronomy/planet_references.json`.
- **III-C – Planety, vykreslení (`planet_layer.gd`, `planets.gdshader`):** jedna sloučená vrstva bodů v **1 draw callu** bez blikání mezi snímky; okluze Měsícem, Sluncem a horizontem řeší hloubka a extinkce stejně ve shaderu i ve shader-free fallbacku. Venuše tak svítí jako Jitřenka ráno a Večernice večer ještě za soumraku, ostatní planety podle skutečné magnitudy a výšky.
- **III-D – Sdílená viditelnost (`scripts/astronomy/sky_visibility.gd`):** jediný `SkyVisibility.evaluate` pro hvězdy, planety i Mléčnou dráhu — automatický soumrak podle skutečné výšky Slunce přes civilní −6°, nautický −12° a astronomický −18° (východ soumraku 0°), dál Měsíc (výška a fáze), počasí a stylizace. Manuální fáze zachovávají původní kotvy Etap I–II (večer/ráno −3,5°, noc plná tma), takže ruční hra se chová stejně jako ve 0.39.0.
- **III-E – Zapojení a nastavení:** vrstvy visí na `AstronomicalSky` jako top-level uzly (nikdy pod škálovanou hvězdnou sférou), sdílejí okamžik, kameru a poloměr a mají shader i `standard` fallback bez vlastních shaderů; přepínače **Mléčná dráha** a **Planety** v `GraphicsSettings [sky]` (výchozí zapnuto) a v panelu Obloha, bez změny `WorldStore.VERSION := 43`. **Kontrakt klasické oblohy je explicitní:** klasický režim skryje hvězdy, Mléčnou dráhu, planety, Slunce i Měsíc a planety ani nevzorkuje. `AstronomicalSky.visible_sky_objects()` vrací jednotné deskriptory viditelných objektů (i prázdné pole v klasické obloze a ve Dni), připravené pro Etapu IV – Planetarium.

### 13.2 Benchmarky (Galaxy Tab A7 A/B/B/A, PC protějšek A/B + standard; plné surové údaje v JSONu)

Zdroj: [benchmarks/astronomical-sky-iii-a7-2026-12-14.json](benchmarks/astronomical-sky-iii-a7-2026-12-14.json). A = `7f42449` (0.39.0), B = Etapa III (`3064b6c` + benchmarkové přepínače `sky_milky_way`/`sky_planets`, herní kód beze změny). Skutečný provoz ve všech bězích (auta i vlaky ujela nenulovou vzdálenost). A7 = Galaxy Tab A7 (SM-T500, Adreno 610), 30 s na pohled, HitchViews both u klíčové scény; PC = RTX 4060 Laptop, OpenGL Compatibility, 1280×720. Hodnoty jsou mean / P95 celého snímku v ms, pokud není uvedeno jinak. Pořadí běhů: **A/B/B/A platí pro Galaxy Tab A7** (klíčová scéna A1–B1–B2–A2); **PC protějšek je A/B + standard, tedy 1 běh na konfiguraci** bez opakovaného ramene.

Galaxy Tab A7, klíčová scéna noc za novu (2026-07-13 23:30, pořadí A1, B1, B2, A2 včetně přeinstalování APK mezi rameny):

| Pohled | A1 | B1 | B2 | A2 |
|---|---|---|---|---|
| zblízka | 23,45 / 25,90 | 23,56 / 25,63 | 23,39 / 25,35 | 23,41 / 25,42 |
| kabina | 25,07 / 31,53 | 26,16 / 32,82 | 26,09 / 33,04 | 25,07 / 31,20 |

- Zblízka bez regrese (rozptyl A1–A2 je drift). Kabina nese konzistentně malou režii B cca +1,0 ms mean a +1,3 až +1,8 ms P95 (max 33,04 ms, stále pod rozpočtem A7 40 ms). Draw cally shodné (zblízka 232 vs 233, kabina 187,5 vs 187,7); primitivy B vyšší o cca 1,5 tisíce (zblízka).

Galaxy Tab A7, další A/B scény (zblízka, pokud není uvedeno kabina):

| Scéna | A | B | Poznámka |
|---|---|---|---|
| Noc za úplňku, zblízka | 23,99 / 26,12 | 24,21 / 26,25 | draw cally B +2 |
| Noc za úplňku, kabina | 25,80 / 32,92 | 26,64 / 33,27 | mean B +0,84 ms |
| Soumrak, Venuše + Jupiter | 24,00 / 26,19 | 23,98 / 26,00 | shodné; planetová vrstva +1 draw |
| Stress kabina, nov (fixture) | 37,65 / 49,21 | 38,08 / 44,94 | B P95 lepší; obě revize nad 40 ms (stav před Etapou III) |
| Noc za novu, mlha | 25,72 / 29,84 | 25,37 / 29,86 | P95 shodné; primitivy B nižší (mlha omezuje i pás) |
| Standard fallback B, nov | — | 23,40 / 25,32 | srovnatelné s plnou shader B (23,56 / 25,63) |
| Automatický den B, 75 s | — | 23,79 / 26,79 | 2 snímky > 45 ms, oba mimo přechod; přechod večer→noc v t = 51,18 s bez špičky |
| Automatický den + období B, 75 s | — | 23,95 / 27,16 | 4 snímky > 45 ms; žádný periodický vzor každých cca 3,2 s |

PC, noc za novu (P95 je saturace obnovovací frekvence 120 Hz, tj. 8,33/8,40 ms; proto rozhoduje mean a počet snímků > 45 ms; maxima cca 520 ms ve všech bězích jsou startovní okno, ne obloha):

| Pohled | A | B | B standard |
|---|---|---|---|
| zblízka | 9,41 / 8,41 (7 snímků > 45 ms) | 8,47 / 8,39 (1) | 9,06 / 8,56 (5) |
| kabina | 9,40 / 8,40 (7) | 9,06 / 8,40 (5) | — |

Izolovaný rozpad režie Etapy III (A7, zblízka, nov, jen B přes `-ReuseInstalled`; mean / P95 / draw cally / primitivy):

| Varianta | mean / P95 | Draw cally | Primitivy |
|---|---|---|---|
| Plná Etapa III (shader) | 23,56 / 25,63 | 233 | 167 090 |
| Bez Mléčné dráhy | 23,43 / 25,43 | 232 | 165 553 |
| Bez planet | 23,43 / 25,81 | 233 | 167 087 |
| Bez Mléčné dráhy i planet | 23,44 / 25,29 | 232 | 165 551 |
| Standard fallback | 23,40 / 25,32 | 233 | 163 257 |
| Baseline A (0.39.0) | 23,45 / 25,90 | 232 | 165 554 |

Mléčná dráha = +1 draw call a +1 537 primitiv, cca 0,0–0,2 ms; planety měřitelně 0 (stejné primitivy i draw cally, cena uvnitř téhož draw/objemu); bez obojího je B na primitivách i meanu shodná s A, takže samotný společný model viditelnosti nemá měřitelnou režii.

- **APK:** A 104 856 770 B → B 105 244 472 B, tedy **+387 702 B (cca +388 KB)**; dominantní položkou je importovaná ETC2 textura Mléčné dráhy (1 398 172 B v assets). Raw `milky_way.png` se vedle `.ctex` **nedublikuje** (v APK je jen textura a 254 B sidecar `.import`). Počet záznamů v APK 776 → 789.
- **Logcat na A7:** plný logcat po bězích B má **0 chybových řádků shaderů** `milky_way.gdshader`/`planets.gdshader` a **0 `SCRIPT ERROR`**; experimentátor navíc odmítá běh při jakékoli chybě Godotu během měření — všech 18 běhů prošlo.

Potvrzovací měření finální sloučené revize **`48d99de`** na Galaxy Tab A7 (stejná metodika, `-KeepInstalled`, skutečný provoz, `FrameGuard off`, `HitchNoProbes`, data v témže JSONu pod `tab_a7_release_confirmation_48d99de`):

| Scéna (`48d99de`, Tab A7) | mean / P95 / P99 (ms) | max (ms) | > 45 ms | Draw cally / primitivy |
|---|---|---|---|---|
| Noc za novu, zblízka | 23,87 / 26,62 / 31,45 | 68,70 | 2 | 233,1 / 167 097 |
| Noc za novu, kabina | 26,21 / 32,68 / 38,76 | 67,04 | 3 | 187,7 / 148 817 |
| Noc za úplňku, zblízka | 24,10 / 26,07 / 27,96 | 61,11 | 1 | 269,1 / 167 225 |
| Noc za úplňku, kabina | 26,60 / 33,20 / 39,77 | 58,81 | 2 | 205,3 / 149 006 |
| Automatický den + období, 75 s | 23,98 / 27,24 / 30,62 | 58,65 | 4 | 267,4 / 166 225 |
| Noc za novu, mlha | 25,32 / 29,88 / 32,35 | 62,02 | 1 | 231,1 / 159 827 |
| Shader-free `standard`, nov | 23,38 / 25,18 / 26,96 | 57,28 | 1 | 233,0 / 163 256 |

- Žádná nová regrese proti `3064b6c`, všechny běžné scény s rezervou pod 40 ms, v 75s běhu s automatickými obdobími bez periodického vzoru ~3,2 s (jen 4 snímky > 45 ms), v logcatu **0 chyb shaderů a 0 chyb skriptů**. Exportované balíčky APK (`789` položek) i Windows PCK (`557` položek) ověřeny: obsahují `hyg_stars.bin`, `data/astronomy/LICENSE` (CC BY-SA 4.0), `ATTRIBUTION.txt`, `MANIFEST.json`, `MILKY_WAY_MANIFEST.json`, `THIRD_PARTY_NOTICES.txt` a komprimované `.ctex` textury bez surových duplicitních PNG/EXR.

### 13.3 Příběh nezávislého review (Sol 6.2 Medium)

Etapu III reviewovalo nezávislé vlákno GPT-6.2 Sol Medium (jen čtení) ve čtyřech kolech; opravy prováděl pracovní agent, vedoucí nálezy posuzoval. První dvě kola řešila především architekturu vrstev (top-level uzly mimo hvězdnou sféru, jeden společný `SkyVisibility`, deterministický DayLight v capture nástrojích, throttle a snapy fallbacku). Třetí kolo našlo čtyři závažné a jednu drobnou vadu:

1. První hvězdy ve standardním fallbacku při velmi slabém soumraku (Slunce −1,1°, cíl cca 0,037) zůstaly prázdné, protože první krok rampy zapekl prázdný mesh a růst viditelnosti nikdy nedosáhl spouštěcího +0,04 ani hranice 0,05.
2. Výstup capture/galerie neověřoval skutečnou normalizovanou cestu pod `%TEMP%` (chybějící `TEMP`, `..` a symlinky).
3. Párování baseline 0.39.0 věřilo jen azimutu, volitelné skupině místo zaznamenané scény a výchozí nule u chybějícího JD; jas a HTML četly soubor odvozený z názvu, ne ověřenou cestu z metadat.
4. Capture slučoval snímky napříč revizemi pod jednu novou top-level revizi a galerie mohla načíst osiřelá PNG podle názvu souboru místo platných záznamů v `metadata.json`.
5. Levý popisek páru shader/standard byl v galerii natvrdo „Shader“ místo odvození ze zaznamenaného `renderer`.

Všech pět nálezů je opraveno včetně regresního testu nízkého soumraku v `tests/deep_sky_integration_checks.gd`; galerie nad čerstvými rendery v `%TEMP%\vlacky-asky3-renders\` po opravách prochází beze selhání.

Čtvrté kolo po opravách třetího kola nenašlo v produkčním kódu žádný P1 ani P2 (produkční kód má 0 P1 / 0 P2); uzavřely ho tři P2 nálezy v nástrojích galerie a dva P3 nálezy:

1. **[P3 produkce] Fallback při dešti na fixním JD:** při Slunci −4° v dešti (cíl viditelnosti ~0,013, maximální alfa hvězdy po útlumu 0,00392 < 0,004) přestavoval prázdný standardní mesh každých 250 ms donekonečna, protože podmínka prázdné přestavby nezohledňovala změnu vstupů. Spouštěč nyní vyžaduje i nárůst viditelnosti nad zapečenou úroveň (+0,002) nebo magnitudového limitu (+0,05); regresní test v `tests/deep_sky_integration_checks.gd` dokazuje doběhnutí bez opakovaných přestaveb v dešti při −4° a dál procházející nízký jasný soumrak −1,1°.
2. **[P2 nástroje] Skutečná kontrola symlinků/junctions u každého zápisu:** capture (`tools/asky3_capture.gd`) prochází před každým zápisem všechny segmenty cesty pod `%TEMP%` přes `DirAccess.is_link()` (instancní metoda Godotu 4.7, junction pozná jako reparse point; soubor dosažený přes linkovaný adresář už ne, proto kontrola po segmentech) a galerie (`tools/asky3_gallery.py`) sjednocuje všechny zápisy (`checks.json`, `gallery.html`, GIF, anotovaná PNG i kopie baseline) do jediné funkce `_assert_safe_write_target` nad `os.path.realpath` cesty i rodiče.
3. **[P2 nástroje] Skutečná kamera a jednoznačný ověřený pár baseline:** capture zapisuje ke každému snímku numerickou pozici a směr živé `Camera3D` (`camera_pos`, `camera_forward`, `camera_pitch_deg`, `camera_yaw_deg`); galerie při párování baseline vyžaduje úhel skutečných směrů ≤ 0,5° (jinak textová kontrola kabiny povinně s náklonem na obou stranách — popis bez náklonu už neprojde), shodu scény a nenulové JD obou stran, kopie externí baseline dostávají jednoznačná jména odvozená z relativní cesty včetně krátkého hashe (dvě podsložky se stejným jménem souboru nekolidují) a pixelová kontrola i HTML používají tutéž jedinou ověřenou cestu páru z metadat.
4. **[P2 nástroje] Atomické zveřejnění snímků a metadat:** každý PNG vzniká nejprve jako `<název>.<run_id>.tmp.png` a teprve po dokončení všech snímků se přejmenuje na cílové jméno; `metadata.json` se zapisuje přes `metadata.json.<run_id>.tmp` a atomické přejmenování; metadata jiné revize se maže ještě před prvním zápisem, takže přerušený běh jiné revize nikdy nepřepíše živý PNG pod dosud platnými metadaty. Galerie zobrazuje jen snímky z platných záznamů `metadata.json` s ověřenou existencí souboru.
5. **[P3 dokumentace] Přesné označení PC vs. Tab A7:** A/B/B/A platí pro Galaxy Tab A7 (§13.2, rejstřík i titul benchmarkového JSONu), PC protějšek je A/B + standard s 1 během na konfiguraci.

Páté až sedmé cílené kolo Sol 6.2 Medium uzavřelo poslední hraniční body nástrojů galerie (`cc2ec3a`, `6c304a8`: striktní kontrola junction před prvním zápisem, sjednocený ověřený baseline pár s numerickým úhlem kamery ≤ 0,5°, čisté atomické `os.replace`) s finálním verdiktem **`Schválit` (0 otevřených P1, P2 i P3)**.

Závěrečné `Full` nad sloučenou revizí `48d99de` (`-Jobs 1`, včetně oprav `0.39.1`): **15 343 kontrol, 0 selhání**.

### 13.4 Otevřené body a další etapa

- **Fyzické ověření PowerVR fallbacku na Moto G73 chybí:** zařízení nebylo během vývoje ani při vydání `0.40.0` připojeno (ověřeno v `adb devices`), takže pro Moto G73 nejsou žádná čísla Etapy III ani finální stabilizace `0.39.0`. Standardní cesta je ověřená na Galaxy Tab A7 (`25,18 ms` P95) i PC, ale fyzický PowerVR BXM zůstává otevřeným bodem v `PLAN.md`.
- **Další etapa:** navazuje **Etapa IV – Planetarium** (koncepce a plán v §14) a poté **Etapa V – Sky Events**.

---

## 14. Etapa IV – Planetarium: koncepce a plán (vedoucí, 2026-12-14)

Větev `experiment/astronomical-sky-iv` nad `main` `9cd057d` (vydání `0.40.0`). Vedoucí Claude Opus 5.5 High (Claude Code), pracovník Muse Ember 1.1 Max, primární nezávislé review Gemini 4 Neon High (Antigravity, jen čtení), specializované review Sol 6.2 Medium jen u sporného matematického, architektonického nebo výkonnostního problému. Do `main` se neslučuje, verze, tag ani vydání se nemění bez pokynu uživatele.

### 14.1 Cíl a principy

Malé interaktivní planetárium přirozeně začleněné do Vláčků. Dítě stojí ve vlastní postavené krajině a dívá se na skutečnou oblohu. Primární uživatel je **předškolní dítě, které neumí číst**: učí se pozorováním, obrázky, dotykem a vlastním objevováním, ne textem.

**Pořadí priorit (upřesnění uživatele 2026-12-14):**

1. Krásné ilustrace souhvězdí, které se jemně objeví po dotyku.
2. Intuitivní ovládání bez čtení (velké ikony, minimum tlačítek, zřetelný návrat).
3. Volné pozorování oblohy (rozhlížení 360°, zenit, zoom).
4. Interaktivní dalekohled.

Hlasový doprovod je jen volitelný doplněk (§14.6). Vše plně offline, astronomicky věrohodné, malebné, plynulé na Galaxy Tab A7; všechny vrstvy planetária volitelné a běžné stavění a hraní nenarušují. Pozorování oblohy nesmí záviset na postavené hvězdárně.

### 14.2 Rozdělení a pořadí dílčích etap

| Část | Obsah | Pořadí a podmínka |
|---|---|---|
| **IV-A Constellations** | Offline katalog 88 souhvězdí ze Stellaria (`western`), spojnice, mapování HIP → HR/HYG, doplňkový kompaktní katalog kotevních hvězd, dětský výběr | Základ, paralelně s IV-C |
| **IV-B Constellation Art** | Licenčně ověřený import ilustrací Johana Meurise s kotevními body, vrstva ilustrací s variantami A/B/C | Po licenčním auditu, navazuje na IV-A |
| **IV-C Sky Explorer** | Režim pozorování oblohy ve 3D, rozhlížení, zoom, dotykový výběr, kompas, izolace od stavění, obnova stavu | Základ, paralelně s IV-A |
| **IV-D Learning bez čtení** | Objevování dotykem, zvýraznění, jemné objevení obrázku, volitelný namluvený český název, volitelné texty pro rodiče | Integrace IV-A–C |
| **IV-E Telescope** | Kruhový okulár, zaměření objektu, Měsíc, planety, Jupiterovy měsíce, Saturnovy prstence, Plejády, blokace Slunce | Až po stabilizaci IV-A–D |
| **IV-F Observatory** | Malá hvězdárna v kategorii Místa (2D i 3D, čtyři období, LOD), cíl postaviček, vstup do pozorování | Poslední; samostatně, pokud vyžaduje změnu navigace nebo ukládání |

IV-A až IV-D tvoří základ planetária. Doporučené rozdělení vydání: **IV-A–D** (planetárium) → **IV-E** (dalekohled) → **IV-F** (hvězdárna), každé po vizuální akceptaci uživatelem. Kvalita prvních částí má přednost před úplností.

### 14.3 IV-A a IV-B – data, licence a import

- **Zdroj:** `Stellarium/stellarium-skycultures`, kultura `western` (`index.json`: `constellations[].id`, `lines` jako polylinie HIP čísel, `common_name`, `image` s `file`, `size` a třemi kotevními body `anchors[].pos` (pixely) ↔ `hip`). Pracovník ověří aktuální strukturu na konkrétní revizi (commit SHA) a zapíše ji do manifestu.
- **Licenční audit (blokující pro produkci):** zvlášť licence spojnic a kotevních dat, licence ilustrací (předpoklad Free Art License 1.3 u kolekce Johana Meurise — ověřit u konkrétních souborů a revize, ne podle licence aplikace Stellarium, která je GPL), podmínky redistribuce, úprav (ořez, škálování, převod alfy, komprese) a atribuce, oddělení od MIT kódu podle vzoru HYG (`data/astronomy/LICENSE` + `ATTRIBUTION.txt` + manifest). Při nejasnosti asset do produkce nejde; náhradní kandidát kolekce OpenSpace.
- **Mapování hvězd:** reprodukovatelné HIP → HR/HYG přes `hygdata_v41.csv` (sloupce `hip`, `hr`, `id`). Hvězdy spojnic a kotev, které nejsou v runtime katalogu 5 070 hvězd, jdou do samostatného kompaktního katalogu (`constellation_stars.bin` nebo rozšíření formátu) **jen pro geometrii**; jejich viditelnost jako bodů se tím nemění (fyzická viditelnost dál podle magnitudy a `SkyVisibility`).
- **Katalog souhvězdí (runtime):** stabilní ID (zkratka IAU), latinský a český název, seznam hvězd, spojnice, referenční bod pro výběr a popisek (střed promítnutých hvězd na sféře), odkaz na ilustraci, klíč budoucí zvukové stopy (`voice_key`), volitelná krátká zajímavost pro rodiče. Velký vůz je podobrazec (asterismus) uvnitř Velké medvědice, ne samostatné souhvězdí.
- **Dětský výběr:** datový seznam (ne v kódu), výchozí cca 20 souhvězdí z kandidátů zadání posouzených podle rozpoznatelnosti obrázku, viditelnosti z 49° s. š., ročních období a pestrosti. Úplný katalog 88 jen volbou v **☰ → Pro rodiče → Obloha**.
- **Balení:** import všech dostupných ilustrací do zdrojového katalogu v `tools/astronomy/` (nástroj stahuje podle SHA, zdroje se necommitují ve velikosti, která by zbytečně rostla). Do APK jdou komprimované runtime textury; pokud by plných 88 neúměrně zvětšilo APK, dětský výběr v plné kvalitě a zbytek v menším rozlišení, nebo oddělený offline balíček — rozhodnutí podle naměřených velikostí.
- **Vizuální integrace ilustrací:** afinní mapování tří kotevních bodů na směry hvězd na sféře (tangentní rovina ve středu kotev), společná rotace s oblohou, okluze hloubkou jako hvězdy, extinkce u horizontu, varianty **A** (téměř průsvitné), **B** (malebné pro děti), **C** (výrazné po výběru). Výchozí: jemné A/B při pozorování, C pro vybrané souhvězdí; nikdy desítky překrývajících se obrázků najednou.

### 14.4 IV-C – Sky Explorer

- Samostatný režim kamery ve stávajícím 3D (ne oddělená aplikace): z nadhledu i z kabiny, rozhlížení 360° v azimutu, náklon až do zenitu, zoom zorného pole, jedno zřetelné tlačítko návratu do původního pohledu.
- Při vstupu se uloží a při návratu obnoví kamera, zoom, sledované vozidlo, aktivní nástroj, stav simulace a natočení; během pozorování se stavební vstup nevyhodnocuje (žádné nechtěné stavění). Simulace dál běží (vlaky jezdí) — pauza zůstává tak, jak ji dítě nastavilo.
- Dotykový výběr nad rozšířeným `visible_sky_objects()` s úhlovou tolerancí (velkorysá pro prst), objekty pod horizontem nebo za terénem/stavbou nevybratelné, deterministické pořadí při překryvu (Měsíc/planeta > jasná hvězda > souhvězdí podle vzdálenosti k referenčnímu bodu), druhé ťuknutí na totéž místo střídá kandidáty.
- Kompas: světové strany ve správném vztahu k mapové konvenci (sever = `−Z`), otáčí se s kamerou, vypnutelný; zvýraznění severu a nápověda k Polárce. Bez magnetometru a GPS.

### 14.5 Ovládání

- V režimu pozorování nejvýš cca 5 velkých ikon: spojnice, obrázky, dalekohled (od IV-E), kompas, návrat; ikona hlasu jen pokud existují nahrávky. Názvy jsou doplněk, výchozí vypnuté.
- Rozšířené volby v **☰ → Pro rodiče → Obloha**: dětský / úplný katalog, názvy, intenzita ilustrací, kompas, namluvené názvy (jen pokud jsou nahrávky; **ve výchozím stavu vypnuté**), krátké texty pro rodiče. **Zvuky zvířat se nepřidávají ani jako volba.** Hlavní menu Prostředí se nepřeplňuje.
- Nastavení jsou preference zařízení v `GraphicsSettings [sky]`, bez změny `WorldStore.VERSION` (dnes 43), pokud k ní nevznikne konkrétní důvod (nejdřív u hvězdárny v IV-F).

### 14.6 IV-D – objevování bez čtení a hlas (upřesnění uživatele 2026-12-14)

- **Základ (povinný):** výběr dotykem → jemné zvýraznění hvězd a spojnic → plynulé objevení ilustrace (varianta C) → možnost přiblížit. Funguje bez textu i bez zvuku.
- **Volitelný namluvený název (výchozí vypnuto, upřesnění uživatele 2026-12-14):** není stěžejní, zapíná se jen v nastavení Pro rodiče. Při výběru souhvězdí, hvězdy, planety nebo Měsíce krátká česká věta typu „To je Lev.“, „To je Jupiter.“. Jen pokud se najde kvalitní, přirozeně znějící a licenčně vhodný český hlas (předem připravené OGG nahrávky distribuované se hrou, offline syntéza jen při přípravě assetů, žádné runtime API).
- **Absence hlasu není blokátor** dokončení etapy. Připraví se jen lehká infrastruktura: `voice_key` v datech, přehrání nahrávky, pokud existuje, jediná aktivní stopa (rychlé přepínání ruší předchozí), respekt k vypnutí zvuku a hlasitosti, tiché chování při chybějící nahrávce, jazyk jako součást cesty.
- **Vynecháno:** zvuky zvířat (včetně nastavení v UI) a delší namluvené vzdělávací informace. Krátké textové zajímavosti pro rodiče jsou volitelné, nezbytné pro ovládání nejsou.
- **Slunce v dalekohledu:** zablokování vizuálně (zavřená clona okuláru, výrazný jednoduchý symbol); věta „Na Slunce se obyčejným dalekohledem nikdy nedíváme.“ jen pokud vznikne hlasová sada.

### 14.7 IV-E – dalekohled

- Kruhový okulár, volné rozhlížení, zoom, automatické zaměření vybraného objektu, snadný návrat; samostatný renderer aktivní jen v režimu dalekohledu (lazy načítání textur).
- Měsíc ze stávající mapy povrchu (případně vyšší rozlišení jen pro dalekohled) se skutečnou fází a orientací osvětlení. Planety z licenčně vhodných zdrojů (NASA/USGS public domain apod., ne AI): Venuše s fází, Mars, Jupiter s pásy, Saturn s prstenci se skutečným sklonem; Galileovy měsíce z algoritmů Astronomy Engine (MIT) s referenčními testy, pokud integrace zůstane přiměřená, jinak do navazujícího plánu.
- Hvězdy zůstávají body (ne koule); pro Plejády a hvězdná pole volitelný doplňkový katalog slabších hvězd HYG načítaný jen v dalekohledu.
- Zřetelně odlišit skutečné zvětšení od výtvarně stylizovaného detailu; poloha a dostupnost objektu vždy skutečné. Slunce je zablokované.

### 14.8 IV-F – hvězdárna

Malá přívětivá stavba (kopule, venkovská pozorovatelna, nebo dalekohled na stojanu) v kategorii Místa, 2D i 3D, čtyři období a LOD podle `AGENTS.md`, cíl postaviček, vstup do pozorování nebo dalekohledu. Animace kopule a příchod postaviček nejsou povinné. Pokud vyžaduje rozsáhlou změnu navigace, ukládání nebo architektury staveb, dokončí se samostatně až po vizuální akceptaci IV-A–E.

### 14.9 Výkon, testy a výstupy

- Vypnuté planetárium a dalekohled: prakticky nulová režie (žádné uzly ani textury do prvního vstupu). Planetárium ≤ 1–2 ms na A7; spojnice v jednom batchovaném meshi, ilustrace v atlasu nebo komprimovaných texturách jen pro viditelná souhvězdí, žádný uzel na hvězdu, spojnici ani kotvu, shader-free fallback zachován.
- A/B benchmark proti `0.40.0` na Galaxy Tab A7 podle zadání (běžná noc, kabina, spojnice, jedna a všechny dětské ilustrace, úplný katalog, rychlé rozhlížení, opakovaný výběr, dalekohled na Měsíc a Jupiter/Saturn, `standard`, automatický den + období), s `-KeepInstalled`; evidence velikostí assetů, APK, paměti, draw callů, prvního otevření a záseků.
- Testy v existujících tematických sadách (astronomie, `view`, UI, Play) podle zadání; `Full` před předáním větších kroků. HTML galerie ze hry (souhvězdí po vrstvách, čtyři období, planetárium, dalekohled) s datem, časem, polohou, kamerou a revizí.

### 14.10 Stav a výsledky (vedoucí, 2026-12-15)

**Hotovo na větvi:** IV-A–IV-E. IV-F zůstává plánem (§14.8): samostatný krok po vizuální akceptaci.

| Část | Výsledek | Podrobnosti |
|---|---|---|
| IV-A/B | 88 souhvězdí (Stellarium `western`, SHA v manifestu), 85 ilustrací Johana Meurise (FAL 1.3), dětský výběr 20 souhvězdí v 1024 px, zbytek v 512 px, lazy načítání po souhvězdí | [data](astronomical-sky-iv-data.md) |
| IV-C/D | režim pozorování (zlatá hvězda), výběr dotykem, kompas s Polárkou, Zpět po úrovních; volitelný hlas Piper `cs_CZ-jirka-medium` (112 OGG, 1,3 MB, výchozí vypnuto) | [explorer](astronomical-sky-iv-explorer.md), [hlas](astronomical-sky-iv-voice.md) |
| IV-E | skutečný pohled (Měsíc 2K, kotouče planet s fází a orientací, Galileovy měsíce, slabé hvězdy do 8 mag) a stylizovaný detail planet v jantarovém rámečku; Slunce zablokované clonou; `standard` s koulemi | [dalekohled](astronomical-sky-iv-telescope.md) |

**Review (Gemini 4 Neon High, jen čtení):**
- IV-A–D: 3 kola, nakonec Schválit (`c723e3a`).
- IV-E: 2 kola. Kolo 1 našlo 6× P1 (převrácené planety, zrcadlené měsíce, mezery v blokaci Slunce, ořezaný Saturn, Zpět, čtverce ve `standard`). Opravy převzal Claude Opus 5.5 High jako eskalaci. Kolo 2 našlo 2× P2, obě opravené (`4e7a21b`).
- Výkonnostní opravy výběru a hlasu: ověřovací review našlo 4× P2 v souběhu (načítání po odchodu, stará věta po zrušení výběru, debounce, zahřívání ve `standard`), všechny opravené (`5cf70baa`).
- Otevřené P1/P2 nejsou.

**Výkon na Galaxy Tab A7 proti 0.40.0** ([JSON](benchmarks/astronomical-sky-iv-a7-2026-12-15.json)):
- Bez planetária je režie nulová, A/B/B/A: `near` P95 25,5 proti 25,9 ms, kabina 33,3 proti 32,5 ms.
- Planetárium: P95 24–25 ms; všechny ilustrace přidají +0,5 ms průměru. Dalekohled: P95 23,6–24,2 ms.
- `standard` planetárium s ilustrací: P95 33,5 ms.
- Automatický den a období beze změny.
- První otevření: planetárium 2 ms (se zahřátím shaderu 6 ms), dalekohled 91–106 ms jednorázově.
- Rychlý opakovaný výběr (benchmark: ťuknutí a skok kamery každých 0,5 s): P95 36,6 ms, pod limitem. Ilustrace se po opravě načítá asynchronně a spojnice se nepřestavují každý snímek. Zbylé pomalé snímky způsobují převážně skoky kamery v harnessu. Hlas se načítá asynchronně; se zapnutým hlasem je P95 34,5 ms a na PC zmizel zásek až 522 ms.
- APK +5,8 MB: ilustrace 8,0 MB, dalekohled 3,0 MB, hlas 1,5 MB, slabé hvězdy 0,6 MB, data souhvězdí 0,2 MB.

**Moto G73 proti 0.40.0** ([JSON](benchmarks/astronomical-sky-iv-g73-2026-12-15.json)):
- Automatická volba vybrala `standard` fallback. Ilustrace se zobrazují, planety v dalekohledu jsou koule.
- Bez planetária je režie nulová, A/B/B/A: nadhled P95 19,7 ms v obou ramenech, kabina 37,2 proti 37,3 ms.
- Kabina překračuje limit 33,3 ms už v 0.40.0, nejde o regresi Etapy IV.
- Planetárium a opakovaný výběr (i se zapnutým hlasem): P95 20,1–22,2 ms. Dalekohled: P95 20,1–20,5 ms.
- První otevření dalekohledu trvá 42–50 ms.

**Finalizace pro 0.41.0 (2026-12-15):**
- Uživatel vizuálně schválil galerii, planetárium i dalekohled. Poslech hlasu zůstává v plánu; vydání neblokuje, protože hlas je volitelný a ve výchozím stavu vypnutý.
- Integrace `origin/main` (opravy nočních simulací, provozu, postaviček a sněhuláka): jediný konflikt byl v `CHANGELOG.md`.
- Z externího review: planeta zapadající během detailu dalekohledu se potvrdila. Detail se teď vrátí do skutečného pohledu, pozorování ani dalekohled se nezavřou; kontrola pro shader i `standard`.
- Kontrola interakcí našla zachované zorné pole dalekohledu po přepnutí pohledu: kamera měla po návratu do 3D 1,9° místo 65°. `SkyExplorer.exit(false)` teď FOV obnoví.
- Benchmarkový nástroj má vlastní validaci astronomických scénářů dalekohledu (globální práh prázdného obrazu zůstal) a ukládá zvolený renderer i u běžné hry.
- Veřejné benchmarkové dokumenty jsou bez adres Tailscale, sériových čísel a osobních cest.
- Závěrečné nezávislé review: GPT-6.2 Sol Medium, jen čtení, nad diffem finalizace. Verdikt „schválit po opravách“, bez P1:
  - P2: validace okuláru vzorkovala složený snímek, takže by prošel i prázdný 3D výřez se světlým rámečkem. Teď se vzorkuje surový SubViewport (`SkyTelescope.eyepiece_texture()`, jen pro čtení) a podmínkou je otevřená clona. Negativní kontrola: černý výřez s rámečkem dal `eyepiece_bright = 0`.
  - P3: novinky slibovaly srpek Venuše i na `standard`. Text je opravený.
- Závěrečné ověření revize `33fc1e11`:
  - import čistý; Full PASS 16 595 kontrol, 0 selhání, bez SCRIPT ERROR a chyb shaderu;
  - export: APK 110 594 766 B (unsigned), Windows zip 67,8 MB;
  - v APK i `.pck` jsou všechny ilustrace (85), hlas (112 `.ogg`), textury dalekohledu, `hyg_faint_stars.bin`, manifesty a licence;
  - staré světy pokrývá sada `world_store` (migrace v16–v42).
- Kontrolní měření finální revize na A7 (`62e52f32`, APK 111 080 013 B, shader):
  - near P95 25,9 ms; Lev s ilustrací 25,5 ms; rychlý výběr 35,2 ms; dalekohled na Jupiter 23,7 ms;
  - vše pod 40 ms, v logcatu bez chyb.
- G73 se na finální revizi neměřil, protože uživatel telefon odpojil. Platí měření Etapy IV ze stejného dne.
- Riziko nástroje: `-ReuseInstalled` neověřuje, že nainstalované APK odpovídá `-Apk`, a tiše měří starší build. Při změně buildu proto instaluj bez něj.

**Delegování ve finalizaci:**
- Ember Max zvládl integraci, opravy i ověření v několika krátkých kolech.
- Vlastní nález pracovníka z kontroly interakcí (FOV) byl cennější než samotné testy.
- Sol Medium našel slabinu v nástroji, kterou předchozí kola review přehlédla.

**Neověřeno:**
- skutečný dotyk a Android Zpět na tabletu rukou dítěte;
- poslech hlasu uživatelem;
- finální revize na G73, včetně `eyepiece_bright` v cestě `standard`.

## Balón, denní planetárium, filtrované Slunce a zatmění (2026-12-20, větev `feature/planetarium-balloon`)

- **Balón (A):** pozorování je vždy z balónu těsně nad nejvyšší statickou scenérií (výška při vstupu a po přestavbě statické geometrie, ne per frame); z kabiny balón stoupne nad tehdejším místem subjektu a dál ho nesleduje (`subject_eye_position` odstraněno). Pohled dolů −60°, jedna near rovina `LANDSCAPE_NEAR`; ťuknutí na krajinu pod obzorem balón klidně přesune (1–2,5 s, clamp na svět + okraj), výběr i směr zůstanou.
- **Den a Slunce (B):** planetárium se otevírá i ve dne (astronomická obloha; tlačítko nese Slunce; žádný auto-exit na fázi „day“, jen prázdná obloha končí). Slunce v katalogu `telescope: "solar"`; nefiltrovaná cesta Slunce dál nikdy neukáže (clona beze změny). Filtr se nasazuje viditelným posuvem přes velké obrázkové tlačítko na cloně; pak černé okolí, koule ve skutečné úhlové velikosti a silueta Měsíce ze `SunMoon` jen kde se překrývá. Tlačítko zatmění: čistá, cacheovaná funkce `SunMoon.eclipse_2026_08_12_best` (nejmenší separace při zdánlivé výšce Slunce ≥ 2°; 49N 16E ≈ 18:00 UTC, separace v tabulce ověřena v `sun_moon_checks` do 0,02°).
- **Povrch Slunce (C):** `tools/astronomy/build_sun_maps.py` skládá ze SDO zhruba jednu rotaci kolem 2026-08-12 (27 dní, denně ~18:00 UTC, HMIIF + 0304; disc přes práh, popisky mimo disc; orientace dokázána driftem skvrn vlevo→vpravo v manifestu). Mapy `data/astronomy/telescope/sun_hmi.jpg` (2048×1024), `sun_304.jpg` (1024×512), `sun_glow.png` — celkem ~255 kB, manifest `SUN_MANIFEST.json` se SHA-256 a kreditem NASA/SDO. Rotace P/B0/L0 podle Meeuse kap. 28 (2. vyd. 29), příklad 28.a napíchán v testech; limb darkening přidává nerotující multiply koule. Velký obrázek je 304 Å koule s glow — ultrafialové v umělých barvách, silueta Měsíce patří jen filtrovanému bílému světlu. Povrch je z léta 2026; jindy jsou skvrny ukázkové (řečeno v návodech i hlavičkách).
- **Ověření:** srovnávací snímek hry 2026-08-12 18:00 UTC proti skutečnému HMI téhož okamžiku — hlavní skvrny na levé straně disku a středová dvojice souhlasí; Měsíc je dole vpravo dle `SunMoon` a tyhle skvrny při zatmění nekryje; nemirrorováno. Snímky: `%TEMP%\vlacky-balloon\` (balón ve 4 sezónách, pohled dolů, denní vstup, posuv filtru, filtrované Slunce + zoom, zatmění, +5 dní, oba renderery; 2000×1200, `model_lod_enabled`).
- **Rizika:** balónové snímky jsou z čerstvého světa (prázdná louka, min. výška) — střechy v záběru nejsou; pólové čepice map jsou domalované (jižní pól v 304 detailu tmavý klín); měření na tabletu se teprve chystá (lead).
