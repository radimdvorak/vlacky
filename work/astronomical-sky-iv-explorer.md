# Etapa IV-C — Sky Explorer (režim pozorování, dotykový výběr, kompas)

Pracovní dokument pracovního agenta pro vedoucího. Větev
`relay/jsi-pracovn-agent-projektu-vl-ky-godot-4-25` nad
`origin/experiment/astronomical-sky-iv` (`47bcc3f` nad main `9cd057d`,
vydání 0.40.0). Do `experiment/astronomical-sky-iv` ani `main` se
nepushovalo. Paralelní větev souhvězdí (IV-A) tímto nedotčena:
`constellation_catalog.gd`, `constellation_layer.gd` ani `data/astronomy/*`
nevznikly ani se needitovaly.

## Co vzniklo

| Soubor | Role |
|---|---|
| `scripts/astronomy/sky_picker.gd` (nový) | Čistý, headless testovatelný výběr z deskriptorů `visible_sky_objects()` + česká tabulka názvů. `RefCounted`, žádné uzly. |
| `scripts/view3d/sky_explorer.gd` (nový) | Ovladač režimu pozorování: vstupní hvězda, kamera rozhlížení, gesta, kompas, ikony, výběrový kroužek, signály. Vlastní `_process` nemá; řídí ho `ViewMode._process`. |
| `scripts/view3d/view_mode.gd` | Tenká integrace: vytvoření exploreru, směr vstupu před ostatní 3D gesta, větev kamery v `_update_camera` (+ sdílený konec `_finish_camera`), skrytí HUD/toolbaru v režimu, layout, snapshot. |
| `scripts/view3d/astronomical_sky.gd` | Jen `explorer_available()` (levné čtení hotového stavu). Deskriptory se nemění; poloměry Měsíce/Slunce doplňuje explorer při výběru z existujících accessorů. |
| `scripts/view3d/vehicle_pick.gd` | Veřejné `occludes(view, origin, direction, limit)` nad existujícím mesh raycastem. |
| `scripts/astronomy/sky_state.gd`, `scripts/view3d/graphics_settings.gd` | Preference `compass` (výchozí zapnuto) a `names_enabled` (výchozí vypnuto) v `GraphicsSettings [sky]` + CLI `--sky-compass=`, `--sky-names=`. |
| `scripts/sky_settings_panel.gd` | Sekce „Pozorování oblohy" na konci panelu: přepínače Kompas a Názvy objektů (poslední řádky, panel scrolluje). |
| `tools/asky4_capture.gd` (nový) | Renderový nástroj IV-C (viz níže). |
| testy | Picker v `tests/deep_sky_integration_checks.gd`; interakce v `tests/view_test.gd` (`_sky_explorer_checks`, `_sky_explorer_cab_checks`). |

Hlavní menu Prostředí se nemění (3 řádky; test `_environment_rows.size() == 3`
prochází dál, protože nic nepřibylo).

## Ovládání

Vstup: jedna velká hvězdicová ikona v pravém sloupci pod tlačítkem
Prostředí. Viditelná je, když je aktivní 3D (nadhled i kabina),
astronomická obloha má co ukázat (`explorer_available()`: hvězdná
viditelnost nad prahem soumraku nebo Měsíc nad horizontem) a fáze dne
není ruční Den. V klasické obloze nikdy. Když je otevřený popover
Prostředí, ikona se nekreslí ani nereaguje — popover nad ní visí a jeho
tlačítka musí zůstat dosažitelná (nalezeno a opraveno testem: bez toho
hvězda kradla tapy spodních tlačítek popoveru).

| Akce | Myš | Dotyk |
|---|---|---|
| Rozhlížení | tah levým tlačítkem | tah jedním prstem |
| Zoom | kolečko (FOV 25°–75°) | pinch dvěma prsty (FOV); pohyb středu prstů zároveň otáčí |
| Výběr objektu | klik (bez tahu) | ťuknutí (uvolnění ≤ 14 logical px od stisku, jeden prst po celou dobu) |
| Zrušit výběr | klik na prázdnou oblohu | ťuknutí na prázdnou oblohu |
| Zpět | ikona šipky vlevo dole, Esc | ikona šipky, Android Back (escapuje jako KEY_ESCAPE) |
| Sever | ťuknutí na severní část kompasu | stejně (plynulý nájezd na azimut Polárky) |

Rozhlížení: azimut 360° (0 = sever −Z, roste k východu +X stejně jako
`SkyMath.world_dir_to_alt_az`), náklon −15° až +90° (zenit). Basis se
staví z explicitního pravého vektoru, ne `look_at`, takže v zenitu
není singularita ani převrácení (ověřeno jednotkovostí sloupců a
determinantem 1). Pohyb prstem je přímý bez lagu; po puštění jemná
setrvačnost (počáteční rychlost z posledních dragů, exponenciální
doběh). Citlivost drží měřítko kabinového pohledu z nadhledu (3 radiány
na menší rozměr obrazovky).

Pozorovatel: z nadhledu stojí na zemi v místě středu pohledu ve výšce
očí 1,6 m — nadhledová kamera je vysoko nad zemí a pohled dolů nemá
přenositelný směr; dítě má vidět krajinu, kterou postavilo, jako
popředí oblohy. Z kabiny jede s vozidlem ve výšce kabiny (lokomotiva
1,25 m, autobus 1,1 m, člun lavička zadní, postavička vlastní oko).
S chase kamerou stojí pozorovatel u vozidla v kabinové výšce místo
v chase offsetu — vědomá odchylka, zdůvodněná v kódu.

## Uložení a obnova

Při vstupu se uloží: režim (LANDSCAPE/CAB), sledované vozidlo, ohnisko,
vzdálenost, yaw nadhledu, `_look_yaw/_look_pitch`, kabinový úhel a
rychlosti, FOV/near/far kamery, viditelnost toolbaru a aktivní
stavební nástroj. Při návratu se vše vrátí a kamera se přepočítá
z parametrů (`_update_camera(0)` se snapem), takže kabina dál jede
s vlakem a nadhled je na stejném místě. Pauza simulace se nikdy
nemění (vlaky jezdí dál; krycí počty entit/historie v testu beze změny).
Skutečná mode změna přes `set_mode` explorer ukončí bez obnovy
snapshotu — nový mód kameru přestaví sám. Vstup při pauze se
neotevře (stejné pravidlo jako ostatní 3D navigace; ikona se nekreslí
pod menu, které pauzu drží). Během režimu je herní toolbar i všechny
3D HUD tlačítka skryté a každý vstupní event spotřebuje nejdřív
explorer — stavební vstup se nevyhodnocuje (test: série tahů a tapů
myší i prstem, počet entit a historie undo beze změny).

Výkon v neaktivním stavu: žádný `_process` exploreru (řídí ho
`ViewMode._process`, když je aktivní); jeden skrytý overlay Control;
`refresh_entry` čte hotový stav oblohy a překresluje jen při změně
příznaku. Jediné trvalé náklady jsou větvení v `_input`/`_process`
a jeden uzel navíc.

## Dotykový výběr

API (`scripts/astronomy/sky_picker.gd`):

- `pick(dir, descriptors, fov_deg, screen_height_px, cycle = 0, max_star_mag = 3.0) -> Dictionary`
- `pick_with_tolerance(dir, descriptors, tolerance_deg, cycle, max_star_mag) -> Dictionary`
- `ranked_candidates(dir, descriptors, tolerance_deg, max_star_mag) -> Array` (wrappery s `distance_deg`, `effective_deg`, `score`, `group`)
- `tolerance_deg(fov_deg, screen_height_px)`, `angular_distance_deg(a, b)`, `angular_radius_of(descriptor)`, `group_of(kind)`, `display_name(name_key)`

Tolerance úhlová: prst 48 px při výšce 1200 px (střed pásma 40–56 px)
přepočtený přes FOV: `fov * 48 / height` (při FOV 60 a 1200 px = 2,4°).
Disk počítá se svým poloměrem (`angular_radius_deg` v deskriptoru;
explorer doplňuje Měsíci a Slunci z `moon_angular_radius_rad()` /
`sun_angular_radius_rad()`). Kandidáti: Měsíc, planety, hvězdy
s `vmag ≤ 3,0`, Slunce jen nad horizontem (`kind: "sun"`), později
souhvězdí. Pod horizontem (`alt_deg ≤ 0`, jinak znaménko směru) nikdy.

Pořadí: skupina Měsíc/planeta (0) > hvězda/Slunce (1) > souhvězdí (2);
uvnitř skupiny úhlová vzdálenost se sčítáním `0,25° × clamp(vmag, −4, 3)`,
pak vzdálenost, pak id (deterministické). Opakované ťuknutí do 64 px a
1,5 s od předešlého cykluje pořadím (`cycle` index modulo počet).

Souhvězdí pro IV-A: deskriptor `{kind: "constellation", dir, angular_radius_deg}`
s referenčním směrem; kandidát je paprsek v poloměru + toleranci,
efektivní vzdálenost `max(0, dist − radius)`, skupina poslední.
Bez poloměru nikdy kandidát. Vedoucí vrstvu napojí tak, že deskriptory
přidá do seznamu předaného pickeru (explorer dnes volá
`visible_sky_objects(true, 3.0)` a doplní poloměry) — místo je
`SkyExplorer.tap_at`.

Okluze terénem/stavbou (průzkum i rozhodnutí): fyzikální collision ve
3D světě není; `VehiclePick` už ale obsahuje levný mesh raycast
s AABB ořezem přes `view.static_root` (terénní deska, budovy, stromy)
a používá ho pro ťuknutí na vozidla. Pro výběr oblohy tedy stačí při
ťuku (ne per frame) projít seřazené kandidáty a přeskočit ty, jejichž
paprsek z oka zasáhne statickou scénu před `far` (`VehiclePick.occludes`,
cap 8 paprsků na ťuk). Pohyblivá vozidla se nepočítají: vlak jedoucí
před Měsícem na něj ťuknutí stále míří (obrazem zakrytý, sémanticky
pořád Měsíc) — stejná konvence jako u postaviček. Omezení: budovy a
krajina jsou statická scéna; když IV-A přidá vlastní drahé meshe, musí
zůstat pod `static_root`, jinak okluze přes ně neplatí.

Zpětná vazba: jediný kroužek (glow výplň + oblouk) promítnutý přes
`Camera3D.unproject_position` na deskriptor; poloměr z úhlového
poloměru deskriptoru, min. 18 px. Signály `sky_object_selected(descriptor)`
a `sky_selection_cleared()` na exploreru. Název se kreslí jen při
zapnuté volbě `names_enabled` (výchozí vypnuto) přes `display_name`.

České názvy (klíče = `name_key`): Slunce, Měsíc, Merkur, Venuše, Mars,
Jupiter, Saturn, Uran, Neptun a 16 hvězd: Polárka hr424, Sirius hr2491,
Vega hr7001, Arktur hr5340, Kapela hr1708, Rigel hr1713, Betelgeuze
hr2061, Prokyon hr2943, Aldebaran hr1457, Altair hr7557, Deneb hr7924,
Regulus hr3982, Spika hr5056, Antares hr6134, Kastor hr2891, Pollux
hr2990 (HR = Yale Bright Star Catalogue, sloupec `hr` v HYG; čísla
ověřena proti katalogu — paměťové shody Kastor 5099/Spika 6558/Antares
5984/Altair 7008/Regulus 2990 byly špatně a jsou opravené). Žádný jiný
text v kódu názvy nerozprostírá.

## Kompas

HUD kreslený `_draw` přes overlay: čtyři směry S (sever), V (východ),
J (jih), Z (západ); sever je dominantní červený hrot s malou
čtyřcípou hvězdičkou (Polárka). Poloha hrotů počítá čistá statická
`compass_point(world_az, camera_az, center, radius)` — pohled na −Z
dává sever nahoře, pohled na +X východ nahoře (testováno). Ťuknutí na
severní část disku plynnule najede azimut na 0 (nejkratší cestou).
Preference `compass` (výchozí zapnuto): přepínač v ☰ → Pro rodiče →
Obloha,sekce „Pozorování oblohy" (společně s Názvy objektů), a ikona
kompasu v režimu. Bez magnetometru/GPS.

## Ikony v režimu a body napojení

V režimu nejvýš 5 prvků: [zpět] vlevo dole (76 px), vpravo sloupec:
kompas disk, pod ním ikony [kompas] (přepínač, aktivní podle
preference), [spojnice] a [obrázky] šedé neaktivní sloty. [dalekohled]
není — skrytý až do IV-E. Slotové cíle se spotřebovávají (ťuk za ikonou
nevybere oblohu) a resolving běží v `SkyExplorer._activate`; vedoucí
IV-A nastaví `explorer.constellation_layer_available = true` a větve
`lines`/`pictures` napojí na svou vrstvu. Rozložení počítá z logical
velikosti a scale faktoru stejným vzorem jako ostatní HUD; ověřeno
renderem na 2000×1200 i 2400×1080 (ikony čitelné, nepřekrývají
střed). `camera.far` v režimu drží 250 (sféra těsně pod far jako
v kabině; okluze terénem jako dosud, ověřeno snímky).

## Testy

Nové kontroly v existujících sadách (`tests/run.ps1`):

- Picker: `tests/deep_sky_integration_checks.gd` `_picker_checks` —
  toleranční matematika, názvy (všech 23 klíčů), pořadí skupin,
  bonus jasnosti, mag limit, horizont, Slunce, poloměr Měsíce,
  cyklování, souhvězdí pod body, preference kompasu/názvů (defaults,
  round-trip, CLI, soubor přes `%LOCALAPPDATA%`).
- Interakce: `tests/view_test.gd` `_sky_explorer_checks` (vstupní
  podmínky noc/klasika/den, vstup při pauze, uložení/observer výška,
  drag myší, zenit a −15° limity a ortonormalita basis, wheel limity
  25/75, pinch, výběr Měsíce/planety/hvězdy na **deterministickém**
  vlastním čase 2025-01-16 21:00 CET přes `--sky-*` mechanismus
  (custom + automatický den = pevný okamžik), signály, prázdná
  obloha ruší výběr, žádné stavění (entiti/historie beze změny po
  sérii gest), kompas geometrie + severní tap + toggle, návrat
  tlačítkem i Esc s obnovou kamery/vozidla/nástroje/pauzy) a
  `_sky_explorer_cab_checks` (vstup z kabiny, oko lokomotivy, drag,
  návrat s obnovou subjektu, pohledu a FOV).

Běhy: view **9874 kontrol PASS** (báze před IV-C 9780; +94), profil UI
**11176 PASS**, profil Full **15437 kontrol PASS, 0 failed suites**
(`%TEMP%\vlacky-tests-0673848bce4e400d9f8e86d49a5a9409\results.json`).
Astronomical Sky I–III beze změny potvrzeno regresí view/Full
(deep-sky kontroly uvnitř view sady). Test kompasu „pohled na −Z ⇒
sever nahoře; na +X ⇒ východ" je statická geometrie
`compass_point` + render `selection_moon` (V nahoře při az 87°).

## Rendery

`tools/asky4_capture.gd` (bez `--headless`, `view.model_lod_enabled = true`,
pauza pro determinismus; vstup/namíření přes API exploreru, ne tapy):
`%TEMP%\vlacky-asky4-renders\iv-c\tablet\` (2000×1200) a `...\phone\`
(2400×1080), každý: `entry_landscape`, `entry_cab`, `explore_south`,
`explore_north` (Polárka), `explore_zenith`, `explore_zoom`,
`selection_planet`, `selection_moon` (s názvem — volba zapnuta jen pro
tento snímek), `parents_sky` + `metadata.json` (JD, lokální čas, poloha
49/16, póza kamery, az/el/fov exploreru, výběr, revize gitu — snímky
vznikly před commity, revize v metadatech je proto báze `47bcc3f`).

## Rizika a neověřené body

- **Skutečný dotyk na tabletu neověřen.** Gesta jsou testována
  syntetickými `InputEventScreenTouch/Drag` (stejný mechanismus jako
  ostatní 3D testy) a rendery na PC; prsty na zařízení, latence a
  rohové případy pinch mohou odhalit ladění prahů (14 px ťuk, pinch span).
- Android Back: předpoklad, že systémové tlačítko přichází jako
  KEY_ESCAPE/`ui_cancel`; neověřeno na zařízení (Godot standard).
- Chase kamera: pozorovatel stojí u vozidla (odchylka od chase offsetu
  zdokumentovaná výše).
- Okluze pokrývá jen statickou scénu a max 8 paprsků na ťuk; husté
  souhvězdí za lesem může vybrat nižšího kandidáta — přijatelné
  chování pro dítě, přesné pro bodové objekty.
- Setrvačnost po puštění může u rychlého švihu přetočit přes cíl;
  koeficienty jsou konzervativní, laditelné konstantami.

## Čas a kola

Práce na větvi v jednom tahu: 9 kol sady view (z toho 1 porovnání
s čistou bází bez změn), 1× profil UI, 1× Full, 4 běhy renderů
(2 rozlišení × 2 pokusy po opravě času), 3 sondy. Doba běhu testů
40+ minut čistého času stroje; odhad celkové práce agenta ~3 hodiny.
