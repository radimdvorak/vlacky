# Vzhled 3D na telefonu — návrh

Aktuální [měření počasí a rozbor dlouhých snímků na Moto G73](3d-weather-phone.md) (2026-11-12): déšť, sníh a večer drží limit; mlha bez pojistky překračuje 33,3 ms. Další ověřování je v plánu.

Návrh 2026-11-11, zatím neimplementováno. Cíl: ostřejší a plastičtější 3D krajina a kabina na Moto G73 (PowerVR BXM-8-256, displej 2400 × 1080) při **P95 snímku ≤ 33,3 ms (≥ 30 FPS)** ve všech případech profilů `tablet` a `camera`. Tablet Galaxy Tab A7 se nesmí zhoršit proti [současnému měření](3d-camera-performance.md).

## Výchozí stav a příčiny

Podklady: [PowerVR měření](powervr-shadows.md) — nadhled 52,8 FPS / P95 22,6 ms, kabina 52,9 / 23,5, nejhorší produkční varianta P95 24,9 ms. Rozpočet na zlepšení je tedy asi **8 ms P95**.

1. **Nízké rozlišení 3D.** `project.godot` má základ 1280 × 720 se `stretch/mode="canvas_items"`. `SubViewportContainer` se `stretch = true` (`scripts/view3d/view_mode.gd`) proto kreslí 3D v logické velikosti 1600 × 720 a výsledek se roztahuje 1,5× na 2400 × 1080. Hlavní příčina rozmazání.
2. **Bez vyhlazení hran.** `viewport.msaa_3d` je mimo profil `original` vypnuté; zábradlí, koleje a závory schodovatí.
3. **Ploché světlo.** Jediné slunce (0,65), barevné okolní světlo (0,25), bez tone mappingu, matné materiály. Stinné a osvětlené stěny se málo liší.
4. **Rozmazané stíny.** Na Androidu `compact_shadows`: jedna ortogonální mapa do 45 jednotek ve výchozí mobilní velikosti.
5. **Ostrá hrana krajiny** proti obloze v nadhledu, bez vzdušné perspektivy.
6. **Křiklavá zem** (jasná limetková) s malým kontrastem vůči cestám a stromům.

## Kroky

Každý krok je samostatný, vyzkoušitelný a má vlastní záznam v `CHANGELOG.md` (Nevydáno). Pořadí: nejdřív levné kroky bez rizika výkonu (C, D), potom rozlišení a vyhlazení (A, B) s měřením, nakonec volitelné (E, F, G).

### Krok C — světlo a barvy

Soubor `scripts/view3d/world_view.gd` (`_ready`, `_sync_environment`).

- Přidat `fill := DirectionalLight3D.new()` **bez stínu** (`shadow_enabled = false`), směr přibližně opačný ke slunci (`rotation_degrees = Vector3(-35, 145, 0)`), barva `Color("c9d6ff")`, energie 0,2; večer 0,12.
- Slunce: den 0,9 (zataženo 0,6, večer 0,4). Okolní světlo 0,3 (večer 0,35).
- `environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC`, `tonemap_exposure` ladit 1,0–1,1 tak, aby jasné barvy (zem, střechy) nepřepalovaly.
- Pokud je `adjustment_enabled` v Compatibility 4.7 funkční (ověřit renderem, ne předpokladem): sytost 0,9, kontrast 1,05. Jinak barvy neupravovat globálně.
- Hodnoty jsou výchozí odhad; doladit podle PC renderů. Neměnit 2D paletu.

Přijetí: PC rendery nadhledu i kabiny ve dne, večer, v mlze a ve 4 ročních obdobích (8+ snímků v temp) ukazují zřetelně odlišené strany domů a vozidel, bez přepalů a bez příliš tmavých stinných stran. Zimní sníh nesmí splynout s oblohou. Cena na telefonu: P95 + ≤ 1 ms.

### Krok D — horizont a vzdušná perspektiva

Soubor `scripts/view3d/world_view.gd`, rovina země v `scripts/view3d/scenery.gd` (ověřit, kde vzniká).

- Trvale zapnout hloubkovou mlhu: `fog_enabled = true`, `fog_density` 0,006 (ladit 0,004–0,008), `fog_light_color` = barva pozadí, `fog_sky_affect = 0`. Počasí „mlha“ ponechá dnešní 0,025.
- Rovinu země zvětšit tak, aby její okraj ve výchozím a nejvzdálenějším nadhledu padl do husté mlhy. Barva okraje stejná jako krajina.
- Kabina: mlha nesmí zakrýt blízké okolí (do ~30 jednotek viditelně čisté).

Přijetí: v nadhledu není vidět ostrá hrana země. Cena P95 + ≤ 1 ms.

### Krok A — 3D v nativním rozlišení (měřit)

Soubor `scripts/view3d/view_mode.gd` (`_ready`, `_resize`, přepočet dotyku kolem řádku 317), případně nová `graphics_settings.gd`.

- Zavést `render_scale: float` (poměr fyzických pixelů 3D obrazu k logické velikosti). Velikost `SubViewport` = `logická velikost × render_scale`, oříznutá na `get_window().size`. `SubViewportContainer` přestane velikost viewportu odvozovat přes `stretch`; zobrazení obrazu přes celou logickou plochu zajistí buď `TextureRect` s `ViewportTexture` (`expand_mode` ignorovat velikost, `stretch_mode = STRETCH_SCALE`), nebo kontejner s nastavenou velikostí a vlastním škálováním. Zvolit to, co zachová vstup — `container.mouse_filter` je dnes `IGNORE` a vstup jde přes `view_mode`.
- Stupně: 1,0 (dnešní stav), 1,25, 1,5 (= nativní na Moto G73). Profil `balanced` (poloviční rozlišení) zachovat jako diagnostiku.
- Výběr vozidla ťuknutím (`vehicle_pick.gd`) musí dál trefovat; přepočet `Vector2(viewport.size) / container.size` přizpůsobit nové struktuře.
- Testovací přepisy: `render_profile` dostane varianty `scale_125`, `scale_150` pro benchmark.

Přijetí: test výběru vozidla v sadě `view` prochází při 1,0 i 1,5; render na PC ostrý; telefon P95 ≤ 33,3 ms při zvoleném stupni.

### Krok B — vyhlazení hran (měřit spolu s A)

- `viewport.msaa_3d = MSAA_2X` na Androidu jako kandidát; alternativa `screen_space_aa = FXAA`, pokud ho Compatibility v 4.7 podporuje (ověřit).
- Měřit matici na Moto G73: {1,0; 1,25; 1,5} × {bez AA; MSAA 2×; FXAA}, se stíny zapnutými, profily `tablet` + `camera`. Zvolit nejkvalitnější kombinaci s P95 ≤ 33,3 ms ve **všech** případech a rezervou ~3 ms na teplo a delší hraní. Očekávaný výsledek: 1,25 + MSAA 2×.
- Výběr podle zařízení: telefon PowerVR BXM-8-256 → zvolená kombinace; ostatní Android zatím 1,0 bez AA (tablet A7 je už na hraně). PC → 1,0 nebo nativní + MSAA 2× (PC výkon stačí).

Přijetí: data matice uložená jako `work/benchmarks/3d-quality-moto-g73-<datum>.json`, souhrn v tomto souboru; vizuální kontrola skutečných snímků z telefonu (screenshot přes adb do temp).

### Krok G — pojistka snímkové frekvence

- Jednoduché dynamické rozlišení ve `view_mode.gd`: klouzavý průměr času snímku za 2 s; nad 30 ms snížit `render_scale` o stupeň (min. 1,0), zpět zvýšit až po 10 s pod 22 ms. Změna nejvýše jednou za 3 s, aby obraz neblikal.
- Neplatí v režimu Šetřit baterii (30 FPS strop by ji rušil) — tam držet pevně stupeň 1,0, nebo měřit čas vykreslení místo času snímku. Rozhodnout při implementaci a popsat.

Přijetí: unit test logiky přepínání (čistá funkce nad posloupností časů snímků), na telefonu žádné viditelné přepínání při běžném hraní.

### Krok E — ostřejší stíny (volitelné, měřit)

- Na telefonu zkusit `SHADOW_PARALLEL_2_SPLITS` s `directional_shadow_max_distance` 40 a `rendering/lights_and_shadows/directional_shadow/size.mobile = 4096`; případně `soft_shadow_filter_quality.mobile` = 1, pokud Compatibility filtruje.
- **Pozor na VLACKY-5:** spustit stejné kontroly jako [PowerVR oprava](powervr-shadows.md) a delší hraní na telefonu; při jakémkoli pádu krok vrátit.
- Tablet A7 ponechat na dnešních ortogonálních stínech.

### Krok F — drobné detaily kresby (volitelné)

- Koruny stromů dvoutónově vrcholovými barvami (spodní část o ~15 % tmavší).
- Falešný kontaktní stín: tmavý průhledný kotouč pod stromy, domy a vozidly — sloučený do statických regionů, u vozidel součást sdíleného modelu. Hodí se hlavně při vypnutých stínech; s nimi ověřit, že nevytváří dvojitý stín.

## Ověření

- Po každém kroku: sada `view` (`tests/run.ps1 -Suite view`), u A také výběr vozidla; jeden PC render nadhledu a kabiny do temp. Úplný běh jen u kroku A (mění vstup) a před vydáním.
- Výkon: `tools/experiment-3d-android.ps1` / `tools/performance_android.ps1 -KeepInstalled` na Moto G73 a u kroků A, B, G také na tabletu A7. Porovnávat stejnou zátěžovou scénu (snapshot jako v [PowerVR měření](powervr-shadows.md)), průměr, P95, maximum.
- Skutečné uložené kolejiště se nepoužívá; screenshoty a logy do systémového temp.

## Doporučené modely

| Krok | Model | Proč |
| --- | --- | --- |
| C světlo, D horizont | Haiku 5.5 | Úprava konstant a jednoho světla podle přesných hodnot; vizuální kontrola PC rendery. |
| F detaily kresby | Haiku 5.5 nebo Sonnet 5.5 | Mechanické, ale slučování do regionů a sdílených modelů vyžaduje pochopit `world_view.gd`. |
| A rozlišení | Sonnet 5.5 | Mění strukturu viewportu a přepočet dotyku; snadno se rozbije výběr vozidla. |
| B vyhlazení, výběr podle měření | Sonnet 5.5, rozhodnutí zkontrolovat Opus 5.5 | Interpretace matice měření z telefonu. |
| G dynamické rozlišení | Sonnet 5.5 | Logika s hysterezí a interakce se Šetřit baterii. |
| E stíny | Opus 5.5 | Riziko pádu PowerVR (VLACKY-5), nutná pečlivá diagnostika. |
| Revize před vydáním | Opus 5.5 | Kontrola celého diffu a měření. |

## Stav implementace (2026-11-11)

Hotovo: expozice a 3D paleta; z dřívějších pokusů zůstaly kontaktní kruhy pod stromy a tmavé půdorysy pod domy.

- **Příčina plochého obrazu:** scéna byla přeexponovaná už před úpravami. Compatibility zesiluje okolní světlo asi 1,7× a slunce asi 2,3× oproti hodnotě energie (změřeno z renderu), proto původních 0,25 + 0,65 dávalo na vodorovné ploše faktor ~1,6 a zelený kanál trávy se oříznul na 255 (`#e7ffa2` místo palety `#bddb99`).
- **Světlo (`world_view.gd`, `_sync_environment`):** den slunce 0,36 `#ffeccc` + okolní světlo 0,41 `#b9c9e6` (teplé slunce, chladný stín), zataženo 0,12 + 0,58, večer beze změny. Horní strana ~1,0, sluneční stěna ~0,8, stinná ~0,4. Tráva se vykreslí v barvě palety (`#c6e79e`).
- **3D paleta (`scripts/view3d/palette.gd`):** sytější louka, les a pole pro jaro, léto a podzim; zima beze změny. Používá ji zem, náspy, podlaha lesa a pole a půdorys domů.
- **Vráceno:** výplňové světlo (po přepočtu zbytečné), trvalá mlha 0,005 (bělila zem do krémova a hranu neschovala) a zvětšená zem. Počasí mlha je jako dřív.
- **Tone mapping nezapnut:** s expozicí ~1,0 není potřeba; vyzkoušet až s oblohou.
- **Kontaktní kruhy a půdorysy:** tmavý kruh pod každým stromem a tmavý půdorys pod domy, bez průhlednosti. Pod vozidla zatím ne.
- **Dvoutónové koruny:** nezavedeny. Při dřívějších pokusech s vrcholovými barvami v ArrayMesh hlásila sada `view` únik objektů při ukončení, ale stejné hlášení se objevuje nepravidelně (asi 2 ze 6 běhů) i na čistém HEAD, takže příčinou nejspíš nebyl ArrayMesh. Je třeba zkusit znovu s opakovanými běhy.
- **Testy:** PC experiment 102 kontrol bez selhání; kontrola ročních období používá novou paletu. `view`: 66 kontrol, výsledek sady kolísá kvůli výše uvedenému úniku.
- **PC renderů před/po:** `vlacky-3d-compare` v systémovém temp (letní nadhled, kabina, řidič, podzim, zima, most).
- **Moto G73, před → po** (profil `tablet`, scéna `regular`: 3 vlaky, 10 aut, 1600 × 720, stíny ano, běžné časování, stejná kopie světa, benchmark ponechán nainstalovaný): nadhled průměr 16,68 → 16,83 ms, P95 20,00 → 19,99 ms; kabina 16,73 → 16,94 ms, P95 19,58 → 19,48 ms; řidič 16,70 → 16,91 ms, P95 20,46 → 21,00 ms; autobus 16,67 → 16,73 ms, P95 19,80 → 19,83 ms; mapa 2D 16,81 → 16,95 ms, P95 19,96 → 20,50 ms. Nejhorší jednotlivé snímky 39–50 ms před i po. Vykreslovací volání +5 až +11 na případ (např. nadhled 213 → 225), kvůli kruhům a půdorysům. Telefon je omezen na 60 Hz (průměr ~16,7 ms), takže rozdíly do ~0,6 ms jsou v šumu a měření neukazuje rezervu GPU; limit P95 33,3 ms je splněn s velkou rezervou. Výsledky: `vlacky-tablet-3d-dee6bb63be1649b5964ca777d11d44ea` (před) a `vlacky-tablet-3d-8dca3c979b2f4d9886605136dab52484` (po) v temp.

## Obloha a horizont (2026-11-11)

- **Obloha:** `ProceduralSkyMaterial` s přechodem podle denní doby a počasí (den `#86b6e4` → `#dcebf0`, zataženo `#9eaab6` → `#cdd6dc`, večer `#46598c` → `#c99f9d`), slunce jen jako světlo (`SKY_MODE_LIGHT_ONLY`), odrazy oblohy vypnuté (osvětlení dál dává okolní barva). Na Moto G73 stojí asi 1–2 ms (nadhled 17,5 ms místo 16,8 ms).
- **Horizont:** deska země je beze změny (`grow(500)`), kolem ní je obruba z několika pásů s barvou ve vrcholech, bez osvětlení a bez stínů, která plynule přechází z osvětlené barvy země do barvy obzoru (`HORIZON_OFFSETS`/`HORIZON_FADE`, do 260 jednotek). Barva vnitřního okraje se násobí faktorem osvětlení (`_ground_lit`, změřeno z renderů: den 1,15/1,18/1,08, zataženo 0,88/0,93/0,95, večer 0,59/0,48/0,47), aby na hraně desky nebyl rámeček. Obruba se staví znovu při změně roční doby, denní doby a počasí.
- **Proč ne mlha:** hloubková mlha (Compatibility) fungovala a vypadala dobře, ale zpomalila telefon: nadhled průměr 23,9 ms (P95 27,3 ms), posun nadhledu P95 30,8 ms, řidič P95 29,9 ms. Diagnostická varianta jen s oblohou (bez mlhy) měla nadhled 17,5 ms, takže cena je v mlze počítané u každého pixelu každého materiálu. Exponenciální mlha zůstává jen pro počasí „mlha“; Compatibility ji vykresluje o 15–20 % světleji než zadaná barva, proto `fog_light_energy` 0,85.
- **Vlastnosti perspektivy:** u nízkého pohledu se celý rozsah vzdáleností nad ~20 jednotek vejde do několika řádků pod obzorem; obruba proto přechází do barvy obzoru už od 15 jednotek za deskou.
- **Měření Moto G73** (profil `tablet`, scéna `regular`, běžné časování, před oblohou → s oblohou a obrubou): nadhled průměr 16,83 → 16,91 ms, P95 19,99 → 20,12 ms; kabina 16,94 → 16,59 ms, P95 19,48 → 18,14 ms; řidič 16,91 → 16,93 ms, P95 21,00 → 20,69 ms; autobus 16,73 → 16,77 ms, P95 19,83 → 20,04 ms; posun nadhledu P95 20,44 ms. Bez znatelného rozdílu, strop 60 Hz. Vykreslovací volání +0 až +1. Výsledek: `vlacky-tablet-3d-755d5d77d470407a9f842078b0acfad0` v temp. Skutečné snímky z telefonu (nadhled, kabina) potvrdily vzhled z PC.
- **Zbývá:** velmi slabý stupňovitý náznak v obrubě (pásy), případně vyhladit větším počtem pásů.
- **PC před/po:** `vlacky-3d-compare-sky` v systémovém temp.

## Stromy a louka (2026-11-11)

- **Barva po instancích:** všechny MultiMesh v `scenery.gd` používají jeden bílý „tinted“ materiál (`vertex_color_use_as_albedo`, sRGB) a barvu nese každá instance. Rodiny se tak neskládají podle barvy, ale podle tvaru a stínění (`slab`, `box`, `ball`, `cone`, `disc`, `tuft`, `bloom`), takže jeden druh meshe je jedno kreslicí volání na blok. Samotný refaktor vzhled nezměnil (rozdíl po pixelech nejvýš 1).
- **Stromy:** listnáče s proměnlivou šířkou, výškou koruny a barvou (léto tři zeleně, jaro světlé zeleně a kvetoucí růžové/bílé, podzim oranžová/červená/žlutá/olivová, zima zasněžené), jehličnany ze tří kuželů ve skupinách (vlny `sin·cos` přes mapu, 5–85 % šance) a keře. Pozice a výšky se nezměnily (variace má vlastní generátor), takže stávající svět zůstává rozložením stejný; zrušena kvantizace výšek. Jemná barevná variace dlaždic lesa a řádků pole.
- **Louka:** trsy ze tří čtyřbokých jehlanů (4 trojúhelníky), květiny na stoncích (bílé, růžové, žluté) a velké měkké skvrny trávy. Trsy a první květina na buňku 256 b. mají stejné buňky a seed jako 2D mapa (`landscape.gd`), navíc 5 trsů, 2 květiny a skvrna na buňku. Nic neleží v buňkách lesa a pole, u kolejí, silnic, vody a budov, vše bez stínů a po blocích 8 × 8 buněk. Zima: sněhové hrbky místo květin a slabé skvrny; podzim slabší skvrny.
- **Testy:** PC experiment 104 kontrol (nově: v lesích jsou jehličnany nebo keře a louka má trsy; počty jsou stejné po opětovném sestavení). `view` kolísá kvůli známému úniku při ukončení (4 objekty, 1 prostředek), stejnému jako na čistém HEAD.
- **Moto G73 před (obloha a obruba) → po** (profil `tablet`, scéna `regular`): nadhled průměr 16,91 → 16,79 ms, P95 20,12 → 19,95 ms; kabina 16,59 → 17,13 ms, P95 18,14 → 20,45 ms; řidič 16,93 → 17,44 ms, P95 20,69 → 21,67 ms; autobus 16,77 → 16,79 ms, P95 20,04 → 20,28 ms; posun nadhledu 16,89 → 17,73 ms, P95 20,44 → 21,89 ms. Kreslicí volání +19 až +28 (nadhled 226 → 254, posun 254 → 281), sestavení krajiny 199 → 245 ms, paměť 110 → 112 MB. Rezerva pod 60 Hz je u posunu nadhledu už jen o něco málo nad 17 ms; limit P95 33,3 ms je splněn s rezervou.
- **Těžká scéna `stress`** (5 vlaků, 32 aut), po: nadhled průměr 19,43 ms, P95 24,08 ms; kabina 18,97 / 22,82 ms; řidič 19,75 / 23,49 ms; autobus 19,30 / 22,95 ms; posun nadhledu 20,10 / 23,24 ms; kreslicí volání 300 (338 při posunu). Srovnání s předchozím commitem pro `stress` nebylo měřeno; dřívější měření zátěže (P95 22,6–24,9 ms) je podobné.
- **PC před/po:** `vlacky-3d-compare-vegetation` v systémovém temp.

## Voda, násep a ploty (2026-11-11)

- **Voda:** potoky i jezera mají tři vrstvy: písečný břeh `#bfb88c`, světlou mělčinu `#8fc4c4` a tmavší hloubku `#5f9fb2`. Hlubší vrstva používá lehce lesklý materiál (`water_material`, drsnost 0,32, odlesk 0,6), který se neslučuje s matnou statikou (`unmerged`), takže na ní může slunce z některých úhlů zaleskat. Mělčina a břeh jsou matné.
- **Násep:** barva země smíchaná ze 40 % s barvou lesa, aby se svah odlišil od louky.
- **Ploty:** u okraje buňky pole, která sousedí s jiným druhem terénu, stojí dřevěný plot (dvě příčky a sloupky) nebo živý plot z keřů, případně nic; styl se mění po blocích 4 × 4 buněk, takže se úseky drží pohromadě. Hrany přes koleje, silnice a vodu zůstanou otevřené. Plot používá instance `slab` (beze stínu) a živý plot `ball` (se stínem), tedy bez nových kreslicích volání.
- **Moto G73, scéna `regular`** (po vegetaci → po vodě, náspu a plotech): nadhled průměr 16,79 → 16,83 ms, P95 19,95 → 18,60 ms; kabina 17,13 → 16,84 ms, P95 20,45 → 20,46 ms; řidič 17,44 → 17,29 ms, P95 21,67 → 21,36 ms; autobus 16,79 → 16,90 ms, P95 20,28 → 20,84 ms; posun nadhledu 17,73 → 18,05 ms, P95 21,89 → 22,27 ms; kreslicí volání +1 až +5; sestavení krajiny ~250 ms; paměť 110 MB. Bez měřitelného rozdílu. Snímky z telefonu potvrdily vzhled velkého světa. Plot jsem na displeji nerozeznal (malý a styl se mění po blocích), živé ploty ano.
- **Vyzkoušeno na PC:** živé ploty u pole v kabině demo světa; dřevěný plot v demu nevznikl (styl bloku).

## Rozlišení 3D, krok A (2026-11-11)

- **Příčina rozmazání:** hra má základ 1280 × 720 s `canvas_items`, takže logická velikost je na telefonu 1600 × 720 a `SubViewportContainer` se `stretch` kreslil 3D právě v ní; okno ji pak roztáhlo 1,5× na 2400 × 1080.
- **Řešení (`view_mode.gd`):** nová proměnná `render_factor` = pixelů 3D obrazu na logický pixel (0 = automaticky). Viewport má vlastní velikost, kontejner `stretch = false` s `scale = logická velikost / velikost obrazu`, takže obraz zabírá celé logické plátno. `pixel_ratio()` = pixely okna na logické pixely. Výběr ťuknutím přepočítává souřadnice podle poměru obrazu ke plátnu. Diagnostický profil `balanced` dává 0,5.
- **Automatická hodnota:** PC nativně (nejvýše 2×), Android podle GPU (`ANDROID_GPU_FACTORS`, zatím jen `BXM8256` = 1,25; ostatní 1,0), aby nebyl žádný neměřený Android zhoršen. Návrh dynamické pojistky je krok G.
- **Měření Moto G73** (profil `tablet`, scéna `regular`, P95 ms / průměr ms; faktor 1 = 1600 × 720, 1,25 = 2000 × 900, 1,5 = 2400 × 1080): nadhled 18,60 / 16,83 → 22,68 / 18,70 → 25,91 / 22,34; kabina 20,46 / 16,84 → 22,10 / 17,57 → 28,02 / 22,10; řidič 21,36 / 17,29 → 27,76 / 22,06 → 35,08 / 28,48; autobus 20,84 / 16,90 → 24,06 / 19,22 → 29,96 / 24,39; posun nadhledu 22,27 / 18,05 → 27,27 / 22,21 → 32,71 / 27,02. Nativní 1,5 u řidiče překročilo P95 33,3 ms, proto je výchozí 1,25.
- **Těžká scéna `stress`** (5 vlaků, 32 aut), faktor 1 → 1,25: nadhled P95 24,08 → 22,57 ms; kabina 22,82 → 22,91 ms; řidič 23,49 → 27,48 ms; autobus 22,95 → 25,16 ms; posun nadhledu 23,24 → 28,54 ms; průměr nejhůř 22,98 ms (posun). Limit P95 33,3 ms drží s rezervou asi 5 ms.
- **Vzhled:** snímek z displeje v kabině je ostřejší než dřív (hrany střech, kolejí, trávy). Faktor 1,25 není plně nativní (2000 × 900 místo 2400 × 1080), obraz se ještě roztáhne 1,2×.
- **Testy:** PC experiment 107 kontrol, nově velikost obrazu a pokrytí plátna při faktoru 1,5, výběr vozidla ťuknutím při faktoru, volba faktoru podle GPU; stávající test výběru je nezávislý na faktoru.
- **Nezměřeno:** tablet Galaxy Tab A7 (Adreno 610) zůstává na faktoru 1; návrh G by dovolil zvýšit rozlišení i tam.

## Vyhlazení hran, krok B (2026-11-11)

- **Co dělá MSAA:** vyhlazuje stupňovité hrany tam, kde se geometrie setkává s pozadím nebo jiným objektem (zábradlí mostu, koleje, siluety stromů a střech). Neostří textury ani barvy a nemění tvary. Zvětšené výřezy PC rendrů: bez MSAA jsou hrany „schody“, 2× je výrazně zjemní, 4× jen o málo víc.
- **FXAA:** v Compatibility nemá účinek (výsledek po pixelech shodný s vypnutým).
- **PC:** MSAA 2× je výchozí (`current_msaa`).
- **Android, PowerVR BXM-8-256: MSAA 2× rozbije obraz.** 3D se nevykreslí a celá obrazovka je jednobarevná zelená; časy snímků přitom vypadají výborně (P95 ~20 ms i při nativním rozlišení), takže benchmark chybu skryl a vznikla falešná čísla. Zachyceno na displeji. Proto `ANDROID_GPU_MSAA` zůstává prázdné a Android MSAA nepoužívá.
- **Ochrana:** benchmark nově zapisuje `picture_colors` (počet barev v mřížce vzorků okna) a `experiment-3d-android.ps1` odmítne výsledek s méně než 12 barvami jako prázdný obraz.
- **Ověřeno na telefonu** (faktor 1,25, bez MSAA, scéna `regular`): 46–132 barev ve všech 7 případech, P95 19,9–27,8 ms, snímek z displeje v pořádku.

## Tablet Galaxy Tab A7 a úroveň pro slabší GPU (2026-11-12)

- **Zjištění:** s dnešním vzhledem (louka, stromy, voda, ploty) měl tablet (Adreno 610, 1280 × 768, bez MSAA) P95 42 ms v nadhledu, 51–57 ms v zoomu a 50 ms při kombinaci (scéna `regular`), tedy pod 30 FPS. Podle profilu `cost` (průměr ms, `regular`): obloha je zdarma, louka stojí asi 4–5 ms a stíny 7–10 ms.
- **Neúčinné:** stínová mapa 1024 (žádný zisk); kmeny a keře bez stínu samy ušetří asi 1,5 ms.
- **Úroveň pro slabší GPU** (`SurfaceDetails.weak`: Android mimo PowerVR BXM-8-256): vzdálené trsy a květiny ustupují (`distance_details`), textury domků a štěrku zapnuty na všech zařízeních (na tabletu neměly měřitelnou cenu), kmeny a keře bez stínu (`lite_casters`) a **sluneční stín jen v kabině a při jízdě autem, ne v nadhledu** (`shadows_in_landscape`).
- **Oprava jasu:** Compatibility svítí směrovým světlem se stínem asi 3,5× silněji než stejným světlem bez stínu (jas země 0,145 + 1,49 × energie se stínem proti 0,145 + 0,425 × bez něj). Dosud proto vypnutí stínů ztmavilo celou 3D scénu, také ruční volba „3D stíny: ne“. `refresh_sun` při vypnutém stínu násobí energii slunce 3,5.
- **Tablet, reference → úroveň (P95 ms):** `regular`: nadhled 43,9 → 26,5, zoom 51,1 → 31,9, kombinace 49,7 → 29,1, řidič 26,7 → 23,9. `stress`: nadhled 42,4 → 32,0, zoom 46,2 → 32,0, kombinace 42,0 → 31,8, řidič 31,4 → 30,9. Limit 33,3 ms drží, rezerva u `stress` je jen ~1 ms; ojedinělé snímky 55–68 ms zůstávají.
- **Vzhled:** snímek z tabletu ukázal zem ztmavlou proti obrubě; po kompenzaci je jas shodný se stíněným (PC: zem `#b3d579` proti `#a9d67e`).

## Stín podle zoomu na tabletu: zamítnuto (2026-11-12)

Zkoušeno: sluneční stín v nadhledu jen při přiblížení (práh `_distance` 24 nebo 30, hystereze 3) a dosah stínu podle vzdálenosti kamery. Tablet, `regular`, P95 ms: úroveň bez stínu v nadhledu 27,3 / 32,5 / 28,7 (nadhled / zoom / kombinace) → práh 24: 26,1 / 40,3 / 38,7 → práh 30: 26,5 / 44,4 / 43,5. Stín při zoomu 18–32 stojí v zoomu 8–12 ms P95 i s kratším dosahem a přepnutí stínu přidává ojedinělé delší snímky (maxima 54–64 ms). Stín v nadhledu na tabletu proto zůstává vypnutý; kód se nezavedl. Kabina a řidič se stínem drží (P95 24–25 ms).

Nápady místo toho: protáhnout kontaktní kruhy pod stromy a domky ve směru od slunce (levný „falešný“ stín bez stínového průchodu, bez nových instancí) a dosah drobností podle zoomu.

## Falešný stín na tabletu (2026-11-12)

- **Řešení:** na slabších GPU (`View.fake_shadows`) se tmavý kontaktní kruh pod stromem a půdorys domku protáhne od slunce na délku stínu při slunci 55° (`_blob`, délka = 0,7 × výška; směr podle `sun.basis`); stejná instance jako dřív, žádný stínový průchod. Pro kmeny a keře se nic nemění. Viditelný je jen tehdy, když sluneční stín nekreslí (nadhled): v kabině a u řidiče se skrývá (`set_fake_shadows_visible`), aby se nepřidávalo překreslení.
- **Omezení:** večer a pozdě odpoledne se délka stínu nemění (je dopočítaná pro denní slunce); u domků je stín při výchozím natočení kamery většinou schovaný za domkem (slunce je vpravo vzadu).
- **Tablet, P95 ms, dnešní úroveň → s falešným stínem** (`regular`): nadhled 27,5 → 27,1, zoom 30,8 → 32,6, kombinace 28,1 → 29,5, řidič 24,7 → 23,6; (`stress`): 31,7 → 30,7, 30,1 → 32,4, 30,9 → 31,3, 30,9 → 30,8. Průměr +0 až +1,9 ms, 9–11 vykreslovacích volání navíc. Limit 33,3 ms drží s rezervou 1 ms v zoomu. První verze, která falešné stíny kreslila i v kabině, zhoršila řidiče ve `stress` z 31,3 na 39,7 ms; proto se tam skrývají.
- **Test:** PC experiment 123 kontrol.

## Dosah drobností podle zoomu (2026-11-12)

- **Řešení:** v nadhledu se `visibility_range_end` trsů a květin odvozuje od vzdálenosti kamery od ohniska `d` (`View.detail_range_for`): pro `d` ≤ 30 sahá k zemi kolem ohniska plus 6 jednotek (poloměr `clamp(d + 6, 24, 34)` na zemi, kamera je asi 0,85 × `d` nad zemí), pro `d` > 30 a v kabině zůstává 24 a drobnosti jsou skryté. Mění se jen vlastnost existujících uzlů, a to při změně zaokrouhlené hodnoty; dávky se nepřestavují. Zapnuto na všech zařízeních včetně tabletu (na žádost uživatele, přestože tam zoom dosáhl P95 33,8 ms).
- **Tablet (vynuceně zapnuto, horní odhad), P95 ms, pevný dosah → podle zoomu:** `regular`: nadhled 28,6 → 27,0, zoom 30,1 → 33,8, kombinace 28,7 → 29,6, řidič 24,0 → 23,5; `stress`: 32,2 → 31,2, 29,7 → 32,2, 31,5 → 32,8, 31,3 → 31,2. V zoomu +2 ms průměru, 11 vykreslovacích volání navíc. Na tabletu je zapnuto přesto, na žádost uživatele; při hraní sledovat zoom.
- **Telefon:** nezměřeno (nebyl připojený); odhad podle poměru výkonu je +1–1,5 ms v zoomu. Změřit při příštím připojení profilem `cost`.
- **Test:** PC experiment 125 kontrol, nově rozsah roste s přiblížením a při oddálení se drobnosti znovu skryjí; snímek `close-zoom`.

## Dvoutónové koruny (2026-11-12)

- **Řešení:** koruny listnáčů (`crown`) a kužely jehličnanů mají šedý gradient ve vrcholových barvách (spodek 0,86 / 0,84, vršek 1,0); bílý „tinted“ materiál ho násobí barvou instance, takže jedna mesh dává každé koruně tmavší spodek a světlý vršek. Počet instancí a vykreslovacích volání se nemění. Dřívější zastavení kvůli úniku objektů při ukončení nesouviselo s ArrayMesh (stejné hlášení se objevuje nepravidelně i na čistém HEAD).
- **Tablet, P95 ms** (`regular`: nadhled 28,6, zoom 32,5, kombinace 29,6, řidič 23,2; `stress`: 31,1, 31,5, 32,0, 30,9): beze změny proti předchozímu měření.
- **Kritérium tabletu** je od teď P95 ≤ 40 ms (25+ FPS); všechna měření výše splňují i původních 33,3 ms kromě ojedinělých odchylek. Test: PC experiment 126 kontrol.

## Rozlišení na tabletu: ostře ve stání, měkce v pohybu (2026-11-12)

- **Měření pevného faktoru** (Galaxy Tab A7, P95 ms, 1280 × 768 → 1600 × 960 → 1920 × 1152): `regular`: nadhled 28,4 → 35,3 → 44,9, zoom 32,1 → 47,0 → 55,8, kombinace 29,6 → 36,2 → 47,9, řidič 23,4 → 33,7 → 43,5; `stress`: 31,9 → 37,4 → 39,5, 31,2 → 38,7 → 46,9, 31,8 → 35,9 → 41,4, 31,6 → 31,5 → 40,3. Pevných 1,25 překračuje limit 40 ms v zoomu.
- **Řešení:** dynamické rozlišení podle pohybu kamery (`ANDROID_STILL_FACTORS`, zatím jen Adreno 610 = 1,25): ve stání se 3D kreslí v 1600 × 960, během tažení, přibližování, otáčení a držení kláves a půl sekundy po nich v 1280 × 768 (`note_motion`, `MOTION_HOLD_MSEC`). Změna velikosti viewportu se děje jen při zahájení a skončení pohybu.
- **Tablet s dynamickým rozlišením** (P95 ms; vp = velikost obrazu na konci případu): `regular`: nadhled stání 36,8, zoom 33,6, kombinace 28,3, řidič stání 33,5, střídavý pohyb a stání (1,5 s / 1,5 s) 34,1; `stress`: 34,2, 40,0, 31,9, 39,5, 32,2. Přepnutí nevytváří znatelné záseky (maxima 47–60 ms jako jinde). V `stress` je zoom a řidič těsně na limitu 40 ms.
- **Poznámka:** řidič a kabina se kreslí ostře i při jízdě vozidla, protože pohyb se pozná podle vstupu hráče, ne podle pohybu kamery.
- **Test:** PC experiment 128 kontrol (volba faktoru podle GPU, `note_motion`).

## Oprava ostrosti v přiblížení a sluneční stín znovu (2026-11-12)

- **Chyba prvního dynamického rozlišení:** statické přiblížení nadhledu (vzdálenost 20) bylo při 1600 × 960 s loukou a drobnostmi na P95 45–48 ms i bez stínu, tedy nad limitem 40 ms. První měření pokrývalo jen pohyb a široký nadhled.
- **Oprava:** ostrost ve stání platí jen v kabině a v nadhledu ze vzdálenosti 26 jednotek a víc (`STILL_MIN_DISTANCE`); v přiblíženém nadhledu zůstává základ 1,0, kde jsou vidět drobnosti.
- **Tablet po opravě** (P95 ms; `regular` / `stress`): široký nadhled ve stání 37,7 / 34,1, přiblížení ve stání 33,5 / 30,7, zoom 31,3 / 31,1, řidič 33,6 / 39,6, střídání pohybu a stání 33,0 / 32,0. Vše pod 40 ms; řidič v `stress` je těsně pod limitem.
- **Stín při přiblížení znovu zamítnut:** statické přiblížení se stínem P95 68 / 57 ms (bez stínu 48 / 45), zoom se stínem 38,6 / 39,2 ms, střídání pohybu a stání 40,9 / 42,8 ms; varianta „jen ve stání“ je ve stání stejně těžká (68 / 56 ms). Kód stínu se nezavedl.
- **Vzdálené ploty a pole:** úplné skrytí řádků polí, plotů a živých plotů ušetřilo v `regular` 0,6–1,9 ms, ve `stress` nic; nezavedeno.

## Telefon po dnešních změnách a nativní rozlišení ve stání (2026-11-12)

- **Telefon po adaptivním dosahu drobností, korunách a rozlišení 1,25** (Moto G73, P95 ms, `regular` / `stress`): nadhled 20,8 / 22,7, kabina 21,3 / 22,8, řidič 26,9 / 25,0, autobus 23,1 / 23,8, pan nadhledu 24,9 / 26,6. Limit 33,3 ms drží s rezervou asi 6 ms; stejné nebo lepší než před těmito změnami (předtím 23,2, 22,0, 27,8, 24,1, 26,9).
- **Nativní 1,5 ve stání ve všech pohledech:** nadhled 24,0 / 24,2, kabina 25,8 / 26,4, bus 29,0 / 30,2, ale **řidič auta 35,4 / 34,0 ms** nad limitem.
- **Řešení:** ostrost ve stání jen v širokém nadhledu a v kabině lokomotivy (`View._still_sharpening_allowed`); řidič a autobus zůstávají na základním faktoru. Platí pro oba přístroje (`ANDROID_STILL_FACTORS`: Adreno 610 1,25, PowerVR BXM-8-256 1,5).
- **Telefon s touto verzí** (P95 ms, `regular` / `stress`): nadhled 23,2 / 22,9 (2400 × 1080), kabina 25,3 / 26,5 (2400 × 1080), řidič 26,9 / 26,5, autobus 22,9 / 24,2 (2000 × 900), pan 27,7 / 30,2. Vše pod 33,3 ms.
- **Měření přes Tailscale:** `adb connect` přes Tailscale na port bezdrátového ladění; telefon se musí nabíjet a být odemčený, port se po uspání nebo restartu změní. První spuštění přes Wi-Fi se jednou zaseklo (klepnutí se ztratilo), opakování prošlo.

## Pojistka podle času snímku (2026-11-12)

- **Řešení:** `scripts/view3d/frame_guard.gd` (čistá třída, jen rozhoduje) a napojení v `scripts/view3d/view_mode.gd` (`frame_guard`, `guard_budget`, `current_render_factor`). Snímky se posuzují v oknech po 90 snímcích; pokud je víc než 5 % snímků v okně nad rozpočtem, rozlišení se sníží o stupeň (násobek 1,0 / 0,85 / 0,7 faktoru, který jinak vychází z tabulky GPU, stání a pohybu). Po 15 s klidu se stupeň vrátí, pokud nejvýš 2 % snímků překračují mez odvozenou od pixelového nákladu vyššího rozlišení (navíc 5% rezerva, nejvýše 0,85 × rozpočet). Pokud konzervativní odhad kvůli CPU práci nestačí, po alespoň 30 s klidu je povolen pomalý reálný pokus; při neúspěchu se další čekání prodlouží. Při explicitním stropu FPS se zohlední čekání na tento strop. Když se rozlišení po návratu brzy sníží znovu (do 20 s), čekání na další návrat se zdvojnásobí (nejvýš 120 s).
- **Rozpočet:** P95 33,3 ms; na slabých GPU 40 ms (25+ FPS); při „Šetřit baterii“ (30 FPS strop) nejméně 1,3 × snímek podle stropu, aby se strop nepovažoval za přetížení. První 3 s po vstupu do 3D nebo po přepnutí pohledu a 1,5 s po každé změně velikosti obrazu se snímky ignorují a jeden pomalý snímek se počítá nejvýš jako 3 rozpočty, takže jednotlivé záseky pojistku nespouští.
- **Benchmarky:** pojistka je ve všech stávajících profilech vypnutá (aby neměnila měření); nový profil `guard` měří vypnutou pojistku, běžný rozpočet a uměle přísný rozpočet 21 ms (`guard_budget_override`).
- **Moto G73, scéna `regular`, 24 s, bez kamerového pohybu** (P95 ms, velikost obrazu na konci, stupeň / počet změn): nadhled vypnuto 25,1 (2400 × 1080), běžný rozpočet 25,2 (2400 × 1080, 0 / 0), přísný 22,6 (2040 × 918, 1 / 1); řidič vypnuto 25,9 (2000 × 900), běžný 25,0 (2000 × 900, 0 / 0), přísný 22,2 (1400 × 630, 2 / 2). Při běžném rozpočtu nic nezasáhlo, při přísném sníženo o 1–2 stupně a P95 klesl o 3,5 až 3,7 ms.
- **Ověření v mlze na telefonu:** [měření a snímky](3d-fog-guard.md) potvrzují snížení a návrat, ale nadhled se vrátil na plný obraz ještě za mlhy a P95 okna stouplo na 34,2 ms. Práh a návrat jsou nyní upravené (119 kontrol sady view); závěrečný telefonní běh byl přerušen při odchodu uživatele. Zbývá ověřit finální kombinaci na telefonu, úplný návrat z druhého stupně, delší hraní při tepelném omezení výkonu a tablet.
- **Testy:** `tests/view_test.gd` (113 kontrol): klid, odolnost vůči záseku, snížení, spodní mez, postupný návrat, zdvojnásobení čekání při kmitání, rozpočet při stropu 30 FPS a násobení faktoru. PC experiment 128 kontrol.

## Domky: předmalované stínování a barevné varianty (2026-11-12)

- **Stínování ve 3D:** `View.paint_walls` označí stěnu domku nebo staniční budovy (`bake_ao`) a rozdělí box po výšce (`subdivide_height` 5); `_Merge.add` pak při slučování vynásobí barvy vrcholů podle výšky ve vlastní mesh: tmavší spodek (až 20 %) a jemně tmavší horní okraj (10 %). Bez dalších instancí, světel a stínů; ostatní povrchy se nemění.
- **Barevné varianty ve 2D i 3D:** `scripts/house_art.gd` (`PALETTES`, `variant(origin)`, `colors`, `shift`): čtyři dvojice stěna / střecha na druh domu, vybrané podle polohy; varianta 0 je původní vzhled. 3D převezme jen relativní změnu proti variantě 0, takže zachová své světelné doladění. `RailFeature._draw` předává variantu do `HouseArt.draw_house`.
- **Tablet** (Galaxy Tab A7, profil `tablet`, `regular` / `stress`, P95 ms; po stínování, varianty jsou jen barvy): 2D 19,4 / 31,8, nadhled 33,6 / 30,6, kabina 27,3 / 39,2, řidič 24,4 / 31,2, autobus 23,9 / 31,3, pan 18,1 / 31,6 (`regular` pan nadhledu 34,8). Limit 40 ms drží; nejtěsnější je kabina lokomotivy ve `stress` (39,2 ms při 1600 × 960). Poslední případ `stress` (pan nadhledu) se nepodařilo zapsat kvůli příliš dlouhému řádku logu.
- **Testy:** PC experiment 133 kontrol, `view` 122 kontrol (varianty: deterministické, rozprostřené, varianta 0 = původní, indexy se zalamují), rychlý průřez 608 kontrol.
- **Neověřeno:** telefon (nebyl připojený), skutečný snímek tabletu s novými barvami, zoom 40/100/250 % ve 2D, večer a sezony.
- **Telefon** (Moto G73, profil `tablet`, `regular` / `stress`, P95 ms): 2D 19,6 / 21,4, nadhled 24,7 / 23,6 (2400 × 1080), kabina 27,9 / 28,5 (2400 × 1080), řidič 27,5 / 27,7, autobus 23,7 / 24,1 (2000 × 900), pan nadhledu 29,1 / 30,2. Limit 33,3 ms drží s rezervou 3 ms; proti předchozímu měření (po vydání 0.7.x) je to o 0–2,4 ms víc, což je v rozsahu šumu (volání beze změny).
- **Měřicí menu:** po přidání dalších profilů (modely, mlha) leželo tlačítko `tablet` na `y = 1094` px, ale displej telefonu má 1080 px, takže skript klepal mimo obrazovku a měření se nespustilo (zůstalo menu). `experiments/view3d/tablet_entry.gd` teď skládá tlačítka profilů do tří sloupců, aby se všechna vešla na obrazovku telefonu i tabletu. Měření vyžaduje, aby měřicí aplikace zůstala na displeji v popředí; po přepnutí do jiné aplikace se uspí a skript čeká do vypršení času.

