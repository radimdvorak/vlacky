# Etapa IV-C — Sky Explorer (režim pozorování, dotykový výběr, kompas)

Pracovní dokument pracovního agenta pro vedoucího. Větev
`relay/jsi-pracovn-agent-projektu-vl-ky-godot-4-25` nad
`origin/experiment/astronomical-sky-iv` (`47bcc3f` nad main `9cd057d`,
vydání 0.40.0). Do `experiment/astronomical-sky-iv` ani `main` se
nepushovalo. Po dokončení jádra IV-C byla sloučena přijatá IV-A/B
(`5538a75`, merge `c66a349`; jediný konflikt `sky_state.gd` vyřešen
součtem obou stran — preference IV-C i souhvězdí vedle sebe) a vrstva
souhvězdí je napojená (integrační commit `05ddfb1`, viz níže).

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

Souhvězdí pro IV-A/B: deskriptor `{kind: "constellation", dir, radius_deg}`
s referenčním směrem (vrstva ho od mergi vrací z
`visible_sky_objects()`); kandidát je paprsek v poloměru + toleranci,
efektivní vzdálenost `max(0, dist − radius)`, skupina poslední.
Bez poloměru nikdy kandidát. Napojení běží v `SkyExplorer.tap_at`
(viz sekce Ikony).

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

## Ikony v režimu a napojení souhvězdí (IV-A/B)

V režimu nejvýš 5 prvků: [zpět] vlevo dole (76 px), vpravo sloupec:
kompas disk, pod ním ikony [kompas] (přepínač viditelnosti kompasu),
[spojnice] a [obrázky]. [dalekohled] není — skrytý až do IV-E.
Rozložení počítá z logical velikosti a scale faktoru stejným vzorem
jako ostatní HUD; ověřeno renderem na 2000×1200 i 2400×1080.
`camera.far` v režimu drží 250 (sféra těsně pod far jako v kabině;
okluze terénem jako dosud).

Souhvězdí (napojeno po mergi IV-A/B přes convenience API
`AstronomicalSky.set_constellation_*`, které zapisuje do `SkyState` —
jediného zdroje, z něhož `refresh()` vrstvu každé frame synchronizuje;
vrstva vzniká lazy při prvním zapnutém módu):

- **Vstup do režimu** nastaví pozorovací defaulty: katalog `kids`,
  spojnice `all`, obrázky `selected` (jen vybrané souhvězdí), výběr
  vyčistí. **Návrat** obnoví módy/styl/rozsah/výběr uložené při vstupu
  (mimo režim tedy platí preference z panelu; výchozí `off`/`off`).
- **[spojnice]** je prostý zap/vyp přepínač (`all` ↔ `off`; zvýraznění
  vybraného souhvězdí dělá vrstva sama svým boostem). **[obrázky]**
  přepíná „obrázky všech dostupných" (`all`, v jemném uloženém stylu —
  po výběru vrací styl ze stavu C na uložený A/B) ↔ „jen vybrané"
  (`selected`). Jas ikony odráží mód (plný/all, tlumený/selected,
  bledý/off).
- **Výběr**: ťuk do `radius_deg` souhvězdí vybírá pod bodovými objekty
  (picker skupina 2); explorer pak nastaví styl `C`, u zapnutých
  obrázků jen pro vybrané, a `set_selected(body_key)` — vrstva fade
  ilustraci sama plynule objeví (~0,8 s). Výběr bodového objektu nebo
  ťuk na prázdno souhvězdí zase zruší (skrytí). Okluze se pro
  souhvězdí testuje na referenčním bodu (středu), ne na celém ploše —
  souhvězdí částečně za domkem může být přeskočené, když je střed
  zakrytý.
- Volitelný název kreslí přednostně `name_cs` deskriptoru, jinak
  tabulku `display_name`.
- **Hvězda uvnitř souhvězdí**: bodový objekt má přednost (kroužek na
  něm), ale souhvězdí, jehož `radius_deg` obsahuje jeho směr, se
  v vrstvě jemně zvýrazní (`set_selected` bez vnuceného stylu C) —
  dítě vidí, kam hvězda patří. Další výběr mimo souhvěstí nebo zrušení
  zvýraznění zase skryje. Deskriptory souhvězdí explorer před pickerem
  sjednocuje na `angular_radius_deg` (vrstva nese `radius_deg`).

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
  tlačítkem i Esc s obnovou kamery/vozidla/nástroje/pauzy,
  souhvězdí: defaulty při vstupu, lazy vznik vrstvy, dvoustavové
  přepínače ikon (spojnice zap/vyp, obrázky všichni ↔ jen vybrané,
  včetně návratu jemného stylu z C po výběru), výběr souhvězdí
  (preferovaný Lev/Orion) pod bodovými objekty se stylem C, hvězda
  uvnitř souhvězdí vyhrává ťuk a souhvězdí zůstává jemně zvýrazněné,
  skrytí po prázdném ťuku i po návratu) a
  `_sky_explorer_cab_checks` (vstup z kabiny, oko
  lokomotivy, drag, defaulty souhvězdí, návrat s obnovou subjektu,
  pohledu, FOV a módů souhvězdí).

Běhy: po mergi IV-A/B a přepínačích view **10152 kontrol PASS**
(zahrnuje i `constellation_checks` IV-A/B), profil Full **15715
kontrol PASS, 0 failed suites**
(`%TEMP%\vlacky-tests-3b199fa4946d438c9d4d2ab43f77d1c5\results.json`).
Před mergí bylo view 9874 a Full 15437 (stejné zprávy).
Astronomical Sky I–III beze změny potvrzeno regresí view/Full
(deep-sky kontroly uvnitř view sady). Test kompasu „pohled na −Z ⇒
sever nahoře; na +X ⇒ východ" je statická geometrie
`compass_point` + render `selection_moon` (V nahoře při az 87°).

## Rendery

`tools/asky4_capture.gd` (bez `--headless`, `view.model_lod_enabled = true`,
pauza pro determinismus; vstup/namíření přes API exploreru, ne tapy):
sada iv-c `%TEMP%\vlacky-asky4-renders\iv-c\tablet\` (2000×1200) a
`...\phone\` (2400×1080) a sada iv-c2
`%TEMP%\vlacky-asky4-renders\iv-c2\tablet\` (2000×1200): `entry_landscape`,
`entry_cab`, `explore_south`, `explore_north` (Polárka),
`explore_zenith`, `explore_zoom`, `selection_planet`, `selection_moon`
(s názvem — volba zapnuta jen pro tento snímek), výběry souhvězdí
(iv-c: Rak; iv-c2: `selection_leo`, `selection_orion`,
`selection_uma`, každý ve stylu C), iv-c2 navíc `explore_all_art`
(obrázky všech dostupných v jemném stylu), `parents_sky` +
`metadata.json` (JD, lokální čas, poloha 49/16, póza kamery, az/el/fov
exploreru, výběr, stav souhvězdí, revize gitu).

## Kolo 3: opravy po nezávislém review + napojení hlasu IV-D

Báze po FF na `11a2cfd` (hlas IV-D). Opravy po bodech review
(Gemini 4 Neon High):

- **P1 #1** Ikony spojnic/obrázků nyní čtou klíče `lines`/`art`
  z `_constellation_modes()` (dříve vždy bledé); testovány stavy
  off/selected/all.
- **P1 #3** Vstupní hvězda se skrývá i při otevřeném menu toolbaru
  (`picker_open()`), cab pickeru a kině (`_popovers_open()`),
  `enter()` všechna menu zavírá; v `ViewMode._input` se neaktivní
  explorer volá až po popover větvích, aktivní hned za modal/pauzu.
- **P2 #5** Android Zpět: `NOTIFICATION_WM_GO_BACK_REQUEST`
  v `ViewMode` při aktivním exploreru → `exit()` + potlačení quitu
  (`auto_accept_quit=false`, obnova odloženě); mimo explorer beze
  změny (žádné `quit_on_go_back` precedent v projektu nebyl).
  Ověřeno simulací notifikace v testu; na zařízení neověřeno.
- **P2 #6/#7** Hvězda uvnitř souhvězdí → jen `set_highlighted(id)`
  přes defenzivní `has_method` na vrstvě (API paralelního vlákna
  v této větvi zatím není; bez API se souhvězdí neoznačuje a
  obrázek se nikdy neukáže). Souhvězdí → `set_selected` + styl C
  jen při art režimu `selected`; v `all` se styl nepřepisuje a po
  zrušení výběru se předvýběrový styl obnoví (`_style_forced`).
- **P2 #8** Živý výběr podle `id`: `refresh_selection_dir()`
  (throttle 200 ms z `update_camera`) přepočítá směr z čerstvého
  snímku deskriptorů; při západu/zmizení výběr sám zruší. Kroužek
  počítá přesnou inverzí `_to_viewport_point()` (`_to_logical_point`
  + projekce offsetu o úhlový poloměr). Test posunem JD +20 min.
- **P2 #9** Asterismus (`kind: "asterism"`, Velký vůz) se nikdy
  nevybírá samostatně (picker skupina -1); ťuk do oblasti vybere
  Velkou medvědici (UMa). Zdůvodnění u `SkyPicker.group_of`.
- **P2 #12** Aktivní explorer spotřebuje všechny pointer/touch/
  klávesové/gestové eventy (`_consume`), kromě emulace dotyku
  z myši (`DEVICE_ID_EMULATION` zůstává false); nic nepropadne
  do `Main`.
- **P2 #13** Klasická obloha, `renderer_kind == "off"` i ruční Den
  režim rovnou ukončí (`refresh_entry` auto-exit s plnou obnovou).
- **Kosmetika vedoucího** U vybraného souhvězdí se nekreslí velký
  kruh výběru (zpětná vazba = obrázek A spojnice); kroužek jen
  u bodových objektů.
- **P3** Okluze souhvězdí po paprsku prstu (`dir`), třetí prst se
  nesleduje (pinch prvních dvou přežije jeho puštění), `Orion` →
  `Ori` v testu, `sky_voice_checks` bez zápisů do `user://`,
  `SkyVoice._enabled()` jen živá property.

Hlas IV-D napojen: preference `voice_enabled` (výchozí false)
v `SkyState`/`GraphicsSettings [sky]` + CLI `--sky-voice=on|off`;
panel Obloha má plný řádek „Namluvené názvy" s ikonou reproduktoru
(žádná ikona navíc v režimu pozorování). Explorer vytváří
`SkyVoice` uzel lazy až při prvním hraní, před každým `play()`
synchronizuje živou preferenci a používá
`SkyVoice.voice_key_for(descriptor)` (mapování §3 iv-voice
dokumentu: souhvězdí z deskriptoru, planeta `planet.*`, Měsíc,
Slunce jen `safety.sun`, hvězdy HR tabulkou). Rychlý výběr se
v jediném přehrávači nahrazuje; ve výchozím stavu se nic nenačte;
ztlumená SFX sběrnice respektována samotným `SkyVoice`.

Testy: view 10189 PASS (nové kontroly P1/P2/P3 + hlas + živý
výběr + Zpět simulace), advanced_play 1170 PASS (hlasové kontroly
včetně mapování klíčů), Full 16148 PASS
(`%TEMP%\vlacky-tests-4ce184e150eb4332ba44ecc979e647b9\results.json`).
Rendery iv-c3 (tablet, 14 snímků, rejected=0): výběr Lva bez
kroužku, hvězda (Sirius) uvnitř souhvězdí s kroužkem u hvězdy,
stav ikon (spojnice vypnuty = bledá ikona), Pro rodiče → Obloha
s řádkem hlasu. Zvýraznění spojnic hvězdou bude viditelné až po
sloučení paralelní větve s `set_highlighted` (v této větvi API
zatím chybí — volání je defenzivní a testované jen když existuje).

## Kolo 4: druhé kolo oprav po ověřovacím review

Báze po FF na sloučenou `bd471b0`; toto vlákno je nyní jediný pisatel
včetně `constellation_layer.gd`.

- **P1 #1** Highlight jde přes `AstronomicalSky.set_constellation_highlighted`
  (ukládá `constellation_highlighted`, `_update_constellations` ho
  každé rámečky znovu aplikuje); přímé volání vrstvy další snímek
  mizelo. Test: `sky.constellation_highlighted == id`, po 2 snímcích
  `layer.highlighted_id == id`.
- **P1 #2 (vážné)** `auto_accept_quit` se už nemění vůbec (Main ho
  drží `false` kvůli `_close_and_save()`). Android Zpět nově přes
  `get_tree().quit_on_go_back`: při vstupu se uloží a nastaví
  `false`, při opuštění se obnoví odloženě s pojistkou session
  (`_explorer_session` — zastaralé obnovení po opětovném vstupu se
  ignoruje). Mimo explorer se Zpět chová jako dosud (quit přes Main).
  Test běží s produkčním `auto_accept_quit = false` a ověřuje, že
  zůstane false po vstupu, exit() i po notifikaci Zpět.
- **P2 #1** Název souhvězdí při `names_enabled` přežil odstranění
  kroužku: kotva popisku (`selection_label_geometry()`) je oddělená
  od geometrie kroužku; snímek `selection_leo_named`.
- **P2 #2** Cache `_art_entries` invaliduje i změna `lat`/`lon`
  (porovnání floatů `_art_set_lat/_lon`, bez formátování řetězců).
  Test: zmrazený čas, přepnutí lon o 180° shodí Lva pod bránu.
- **P3** `entry_shown()` bere i `not _popovers_open()`; volání
  neexistujícího `world._close_environment()` odstraněno (zavření
  prostředí jde přes `ViewMode._close_env_panel()`); emulované
  eventy se při aktivním exploreru spotřebují bez `_consume`;
  standard art throttle nestaví žádný `art_key` v ustáleném snímku
  (elementwise porovnání id, test na `key_builds`) a každá nová
  `std_mesh` rotuje podle své vlastní bake basis
  (`_std_art_mesh_basis`); `_uniform_cache.erase` při výměně
  materiálu za běhu v `_art_material`; pořadí Měsíc vs. souhvězdí
  ve standard cestě je přes `render_priority` (Měsíc 2 > linky 1 >
  obrázky 0), ne vzdálenost — komentář u materiálu + testy;
  capture před snímkem hvězdy vypíná art `all`; překlep
  „nikdy bez upscalu" → „vždy bez upscalu" v THIRD_PARTY_NOTICES;
  testy `SkyPicker.group_of("asterism") == -1` a persistence
  `voice_enabled` (round-trip, GraphicsSettings soubor, CLI
  `--sky-voice=on|off`, výchozí false i při chybějícím souboru).

### Selhání (b) LOD postaviček — nález

Kontrola `A fresh challenger cannot evict young holders…`
(`tests/character_lod_checks.gd:5673`) selhala 1× ve Full vedoucího
na `bd471b0` (halda Jobs 3). Reprodukovat se nepodařilo:

- tato větev: `-Suite view -Jobs 1` 2× PASS (10220 kontrol) a Full
  PASS (16179 kontrol, view v něm PASS);
- čistý `origin/main` (`9cd057d`) v dočasném worktree: `-Suite view`
  PASS (9780 kontrol);
- Etapa IV se LOD postaviček nedotýká (`git log origin/main..bd471b0`
  nad `character_lod_checks.gd`/`character*` je prázdný) a hlava main
  sama nese commit o reálném čase smyčky v throttle testu — jde o
  časově citlivou throttle oblast.

Klasifikace: nestabilní (flaky) časově citlivý test, ne regrese
Etapy IV. Dle zadání neopravováno; četnost 1 selhání z 5 běhů
(včetně vedoucího Full), 0/4 v tomto kole.

Testy kola: view 10220 PASS ×3, Full 16179 PASS
(`%TEMP%\vlacky-tests-be565f0af0d146deb6a3eb00c0081bc9\results.json`).
Rendery iv-c3/tablet doplněny o `selection_star_in_constellation`
(nyní se zvýrazněnými spojnicemi, art jen vybrané) a
`selection_leo_named` (název bez kroužku).

## Výkon

Měření Galaxy Tab A7, 0.40.0 (A) proti Etapě IV (B), 30 s na pohled
(respektive 75 s u automatického cyklu); plná čísla a metoda:
[benchmarks/astronomical-sky-iv-a7-2026-12-15.json](benchmarks/astronomical-sky-iv-a7-2026-12-15.json).

| Scéna (A7) | A: mean/P95 | B: mean/P95 | Rozdíl |
|---|---|---|---|
| Noc za novu, near | 23.6/25.9 ms | 23.7/25.5 ms | nulový (drift) |
| Noc za novu, cab | 26.3/32.5 ms | 26.3/33.3 ms | nulový (drift) |
| Planetárium jen spojnice | – | 21.7/24.0 ms | baseline exploreru |
| Planetárium 1 ilustrace (Lev) | – | 21.7/24.9 ms | +0.01 ms mean vs. spojnice |
| Planetárium všechny ilustrace | – | 22.2/24.4 ms | +0.53 ms mean vs. spojnice |
| Rychlé rozhlížení 36°/s | – | 21.5/24.8 ms | bez ceny |
| Opakovaný výběr po 0,5 s | – | 25.8/36.6 ms | +4.1 ms mean; 8 snímků >45 ms, max 199 ms |
| Opakovaný výběr po opravě | – | 24.6/36.6 ms | mean −1.2 ms; 15 snímků >45 ms (45–50 ms), max 98.8 ms |
| Opakovaný výběr s hlasem | – | 23.9/34.5 ms | 13 snímků >45 ms, max 96.0 ms |
| Lev po opravě (kontrola) | – | 22.2/25.5 ms | 0 snímků >45 ms, max 37.6 ms |
| Dalekohled Měsíc / Jupiter / detail Saturnu | – | 20.4–20.9/23.6–24.2 ms | plynulé, draws 37–42 |
| Standard fallback: Lev / Jupiter | – | 23.9/33.5 ms, 21.0/24.3 ms | Lev pomalejší v chvostu |
| Auto den + sezóny (75 s) | 24.3/27.6 ms | 24.3/27.7 ms | nulový |

- Nulová režie Etapy IV v běžné hře: mean shodný na ≤0,1 ms; draw calls
  B trvale +6 (vrstva souhvězdí) bez časového dopadu. Limit A7
  P95 ≤ 40 ms splněn všude.
- První otevření planetária na A7: synchronní `enter()` 2.0–2.2 ms,
  bez jednorázového záseku >45 ms. První otevření dalekohledu:
  91–106 ms (jednorázové sestavení textur/katalogu, jen první otevření).
- Jediný nález nad odhadem: opakovaný výběr objektů každých 0,5 s je
  občasný zásek (nejdelší 199 ms); protočení a statické režimy jsou
  levné. Opraveno a přeměřeno, viz níže.
- **Oprava opakovaného výběru** (klíč `reselect_after_fix` v benchmark
  JSONu). Příčiny změřené na PC dočasnými sondami `Time.get_ticks_usec()`:
  během prolínání výběru se celý mesh spojnic stavěl v každém snímku
  znovu (1,3–1,6 ms na PC; při výběru po 0,5 s prolínání nikdy
  neskončilo), synchronní `load()` ilustrace stál 2–7 ms a první načtení
  shaderu ilustrace 0,6–1,2 ms. Oprava: prolínané souhvězdí má vlastní
  malý mesh (ustálený mesh se staví jen při změně sady nebo výběru),
  ilustrace se načítá přes `ResourceLoader.load_threaded_request`
  (nejvýš jeden požadavek, zrušený výběr se zahodí, obrázek se rozsvítí
  až po načtení, `snap` zůstává synchronní) a shader ilustrace se zahřeje
  při vstupu do pozorování. Standard fallback jde stejnou cestou.
- Výsledek na A7 (`reselect`): mean 25,8 → 24,6 ms, P50 24,8 → 23,1 ms,
  max 199 → 98,8 ms (nyní první ťuknutí), **P95 beze změny 36,6 ms** a
  snímků nad 45 ms 15 místo 8 (většinou 45–50 ms). P95 určují snímky
  s ťuknutím: výběr kandidátů v harnessu, `tap_at` (okluze ve sdíleném
  `vehicle_pick.gd`, `visible_sky_objects`, řazení) a jedna přestavba
  plánu a ustáleného meshe spojnic. Pomalé snímky se 117–202 změnami LOD
  vznikají okamžitým skokem kamery harnessu, ne výběrem (na PC se 500ms
  zásek v `RenderingServer.draw` objevil i v běhu jen se skokem kamery
  bez ťuknutí). Kontrola Lev: P95 24,9 → 25,5 ms (drift relace),
  0 snímků nad 45 ms. `enter()` 2,1 → 6,4 ms (jednorázové zahřátí).
- **Známé omezení scénáře `reselect`** (rozhodnutí 2026-12-15): P95 se
  dál neladí. Pomalé snímky jsou převážně artefakt harnessu, který
  každých 0,5 s okamžitě přeskočí kamerou na nový cíl (dítě ťuknutím
  kamerou neskáče). P95 36,6 ms je pod limitem A7 40 ms a mean i max
  se zlepšily. Snímky nad 45 ms se v tomto scénáři nepovažují za
  regresi, dokud zůstávají v pásmu 45–50 ms a P95 pod 40 ms.
- **Oprava hlasu.** Synchronní `ResourceLoader.load` jednoho OGG trval
  na PC 13–22 ms, se zapnutým hlasem tedy zásek při každém novém
  výběru. `SkyVoice.play()` nyní nahrávku z cache přehraje hned, jinak
  pošle `load_threaded_request` a přehraje ji až po načtení (polling
  v `_process` jen během čekání). Čeká nejvýš jeden požadavek, novější
  výběr starší přebije a zrušená nebo stará nahrávka nikdy nezazní
  (doběhlé načtení jen uloží do cache LRU 8); `stop()` ruší i čekání.
  Testy načítají synchronně (`load_sync`). Harness má přepínač hlasu
  (`-SkyBenchVoice on` v `experiment-3d.ps1` i
  `experiment-3d-android.ps1`, jen se `-SkyExplorerScenario`).
- PC `reselect` se zapnutým hlasem, 2 × 30 s na verzi (mean main
  update běh 1/běh 2): synchronní hlas 4,63/4,74 ms, nejdelší snímek
  522/26,7 ms, snímků nad 20 ms 3/1; asynchronní hlas 4,49/4,71 ms,
  nejdelší snímek 23,2/24,9 ms, nad 20 ms 1/2. V každém běhu 12
  přehrání, nová verze 12 požadavků na načtení.
- A7 `reselect` se zapnutým hlasem (asynchronní hlas, 30 s, klíč
  `reselect_after_fix.voice`): mean 23,9 ms, P50 22,6 ms, **P95 34,5 ms**,
  P99 45,0 ms, max 96,0 ms, 13 snímků nad 45 ms; 13 přehrání a 13
  požadavků na načtení. Proti stejnému scénáři bez hlasu (24,6/36,6 ms,
  15 snímků nad 45 ms) beze zhoršení, rozdíl je v driftu relace.
- Velikosti: APK A 105 246 284 B, B 111 066 573 B (+5 820 289 B).
  Skupiny v B: ilustrace souhvězdí 8 044 636 B, hlas 1 472 632 B,
  textury dalekohledu 2 971 628 B, `hyg_faint_stars.bin` 582 656 B,
  data souhvězdí 216 495 B (nekomprimovaně v APK); žádné volné
  zdrojové duplikáty.
- Mezery (A7 běh): PC protějšek se pro Etapu IV neměřil (jen
  ověření harnessu před tabletem); Saturn měřen k opozičnímu
  datu 2017-06-15 (fázový anchor harnessu posouvá capture pin
  2017-09-20 pod práh viditelnosti).

### Moto G73 (PowerVR, renderer auto → standard)

Stejná sada po opravách výkonu (`a046eed1`); plná čísla:
[benchmarks/astronomical-sky-iv-g73-2026-12-15.json](benchmarks/astronomical-sky-iv-g73-2026-12-15.json).

| Scéna (G73) | A: mean/P95 | B: mean/P95 | Rozdíl |
|---|---|---|---|
| Noc za novu, near | 16.8/19.7 ms | 16.8/19.7 ms | nulový |
| Noc za novu, cab | 24.7/37.3 ms | 24.9/37.2 ms | nulový; P95 nad limitem 33.3 v obou revizích |
| Planetárium jen spojnice | – | 17.0/20.5 ms | baseline exploreru |
| Planetárium 1 ilustrace (Lev) | – | 16.8/20.1 ms | −0.27 ms mean vs. spojnice |
| Planetárium všechny ilustrace | – | 16.9/20.3 ms | −0.12 ms mean vs. spojnice |
| Opakovaný výběr po 0,5 s | – | 17.4/22.2 ms | po opravách levné (A7 před opravami 36.6) |
| Opakovaný výběr + hlas zapnutý | – | 17.3/22.0 ms | hlas cenu nepřidává |
| Dalekohled Měsíc/Jupiter/detail Saturnu | – | 16.7–16.9/20.1–20.5 ms | standard, plynulé |

- Renderer auto vybral na PowerVR `standard` (doloženo snapshoty
  dalekohledu i screenshoty: koule Jupiteru skutečné úhlové
  velikosti a ilustrace Lva se zobrazí; screenshoty v %TEMP%).
- První otevření dalekohledu 42–50 ms (rychlejší než A7).
- Jupiter: PS1 dvakrát odmítl běh blank-check prahem
  (picture_colors=11 < 12) – malá světlá koule na černém poli;
  čísla jsou z hitch summary prvního pokusu, scénář ok=true.
- Limit G73 P95 ≤ 33,3 ms splněn všude kromě pohledu cab
  (37–38 ms v A i B – předexistující, ne regrese Etapy IV).

## Rizika a neověřené body

- **Skutečný dotyk na tabletu neověřen.** Gesta jsou testována
  syntetickými `InputEventScreenTouch/Drag` (stejný mechanismus jako
  ostatní 3D testy) a rendery na PC; prsty na zařízení, latence a
  rohové případy pinch mohou odhalit ladění prahů (14 px ťuk, pinch span).
- Android Back: obslouženo přes `NOTIFICATION_WM_GO_BACK_REQUEST`
  (kolo 3) a ověřeno simulací v testu; na reálném zařízení
  neověřeno (chování `quit_on_go_back`/`auto_accept_quit`).
- Chase kamera: pozorovatel stojí u vozidla (odchylka od chase offsetu
  zdokumentovaná výše).
- Okluze pokrývá jen statickou scénu a max 8 paprsků na ťuk; husté
  souhvězdí za lesem může vybrat nižšího kandidáta — přijatelné
  chování pro dítě, přesné pro bodové objekty.
- Setrvačnost po puštění může u rychlého švihu přetočit přes cíl;
  koeficienty jsou konzervativní, laditelné konstantami.

## Čas a kola

Jádro IV-C: 9 kol sady view (z toho 1 porovnání s čistou bází bez
změn), 1× profil UI, 1× Full, 4 běhy renderů, 3 sondy. Integrace
IV-A/B po mergi: 2 kola view, 2 běhy renderů, 1× Full. Doba běhu
testů ~50 minut čistého času stroje; odhad celkové práce agenta
~3,5 hodiny.

## Galerie (reprodukovatelná HTML galerie Etapy IV z renderů hry)

Jeden příkaz vyrobí celou galerii do `%TEMP%\vlacky-asky4-gallery\`
(rendery 2000×1200, `view.model_lod_enabled = true`, logy a
`index.html` tamtéž, nikdy do repozitáře):

```
python -B tools/asky4_gallery.py
```

Volby: `--section=constellations|seasons|planetarium|telescope|sequence|standard`
(jinak vše), `--skip-telescope`, `--godot=<exe>`, `--output=<složka pod %TEMP%>`.
Engine se bere z `GODOT_CONSOLE`, jinak z výchozí cesty Godot 4.7.2.
Ovladač spouští `tools/asky4_gallery_capture.gd` (souhvězdí po
vrstvách, čtyři období, planetárium, sekvence, standard fallback a
pole 1°) a znovu použitý `tools/asky_telescope_capture.gd`
(dalekohled), pak z obou `metadata.json` postaví statické
`index.html` bez externích závislostí: mřížka karet s náhledy
(odkaz na plné PNG), popiskem a metadaty (datum a čas, poloha
49° s. š. / 16° v. d., kamera azimut/výška/FOV, renderer, revize
gitu). Snímky, které se nepodaří vyrobit, se v galerii objeví jako
chybějící karty s důvodem z metadata.

Obsah: 9 souhvězdí (Lev, Rak, Velká medvědice, Malá medvědice,
Labuť, Pegas, Drak, Velký pes, Orion) × 5 vrstev (jen hvězdy /
spojnice / jemná ilustrace / zvýrazněná po výběru / s názvem)
v kulminačních nocích pro 49° s. š. + skupiny Orion–Velký pes–Býk
a Labuť–Lyra–Orel; čtyři roční období (noc, pozorování
s ilustracemi, jih + sever; zima v jasném počasí nad sněhem —
se sněhovým počasím penalta magnitudy +1,8 ilustrace téměř
zneviditelní, viz `winter_south` z prvního běhu); planetárium
(vstupní zlatá hvězda, pozorování, zenit, kompas, výběr souhvězdí
a planety, Pro rodiče → Obloha); dalekohled (Měsíc úplněk/srpek,
Jupiter skutečný pohled + detail, Saturn, Mars, Venuše, Plejády,
blokace Slunce, srovnání pohledů, okuláry A/B/C, pole 3°/1°/0,4°,
standard fallback vč. Lva); sekvence 8 snímků jedné návštěvy
(vstup → rozhlédnutí → ťuk na Lva → ilustrace → dalekohled →
Jupiter → detail → zpět).
