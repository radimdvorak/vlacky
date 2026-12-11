# Character Art VI – animace človíčků

Experimentální větev `experiment/character-art-vi-animation` z `da2e435` (0.35.0). Animace jsou ve výchozí konfiguraci **vypnuté**; nic z toho není ve vydání.

## VI-A – architektura a výtvarný pilot chůze

### Výchozí stav (zjištěno na `da2e435`)

- Človíček je **jeden sloučený `ArrayMesh` s vertex colors a jeden sdílený materiál** `view.vertex_material()` (`scripts/view3d/person_model.gd:6`), tedy jeden draw call. Barevné varianty jsou samostatné meshe v cache tvarů a variant (`look × LOD × dress`, LRU strop 540, `scripts/view3d/model_lod.gd:62`).
- LOD jen vyměňuje `mesh` jediného `MeshInstance3D` (`model_lod.gd:563`); hranice postaviček `CHARACTER_MEDIUM` 25 a `CHARACTER_NEAR` 70 (`model_lod.gd:11`).
- Polohu nastavuje `WorldView._sync_payloads()` (`scripts/view3d/world_view.gd:2134`). Postavičky s nezměněným `PayloadKey` se přeskočí (`world_view.gd:2264`), takže stojící postavičky dnes nestojí každý snímek nic.
- Pohled z očí skrývá vlastní model přes vrstvu 2 (`_apply_subject`, `world_view.gd:2314`); kamera používá `figure_frame()` bez výskoku.
- Existující pohyby: výskok po ťuknutí (`PayloadPose.hop`, posun celého modelu), kolébání lodě (`world_view.gd:1654`), zakývání sněhuláka tweenem (`world_view.gd:441`), houpačka a kolotoč jako samostatné pivoty (`scripts/view3d/playground.gd`). Kostru ani shader pro animaci postav projekt zatím nemá.
- Renderer: `gl_compatibility` na PC i mobilu (Godot 4.7).
- Chůze: `WALK_SPEED` 70 jednotek/s (`scripts/figure_walks.gd:19`) × `SCALE` 0,02 = **1,4 jednotky 3D/s** při výšce človíčka ≈ 0,56, tedy ≈ 2,5 výšky postavy za sekundu. To je na hračku rychlé: krok bez klouzání vyžaduje buď dlouhý krok, nebo vysokou kadenci. Výtvarný kompromis je hlavní otázka pilotu; herní rychlost se neměnila.

### Porovnání přístupů (posouzení vedoucího)

| | A – pevné části / celý model | B – malý skelet | C – vertex shader + parametry instance |
|---|---|---|---|
| Draw calls | celý model: 1; samostatné nohy a ruce: 3–5 na človíčka | 1 | 1 |
| CPU | celý model: transformace uzlu jen u pohybujících se postav; části: 4 transformace navíc | `Skeleton3D` na instanci, pózy kostí každý snímek | 1× `set_instance_shader_parameter` u pohybující se blízké postavy |
| GPU | beze změny | skinning ve vertex shaderu | několik `sin`/rotací na vrchol (≈ 2 500 vrcholů LOD0) |
| Sdílení meshe | ano / rozpad na části | ano, plus `Skin` | ano, beze změny cache |
| Vertex colors | ano | ano | ano (část a váha v UV2, ne v barvě) |
| Sezónní oblečení | celý model ano; části nutí řezat 324 kombinací | váhy pro každé oblečení | váhy se pečou při stavbě tvaru, sukně a kabát mají vlastní váhy |
| Tři LOD | ano | kostra pro každou úroveň | LOD bez atributu zůstane statický automaticky |
| Zvířátka | omezeně | ano, ale těžké | ano, stejný mechanismus s jinými částmi |
| Paměť | 0 / víc uzlů | kostry a `Skin` na instanci | +8 B na vrchol (UV2) |
| Compatibility | ano | ano, ale nejvyšší CPU cena | **nutno ověřit `instance uniform` v GLES3** |
| Složitost | nízká, ale nestačí na chůzi | vysoká, „animační engine“ | střední, jeden shader + malý pomocník |

**D – předpočítané fáze chůze jako meshe** (výměna meshe po snímcích) je zamítnuto předem: násobí cache tvarů a variant (× počet fází), což zadání bez rozpočtu zakazuje. **CPU deformace meshe** je zamítnuta (kopie geometrie na instanci).

**Doporučení pro prototyp: C.** Zachová jeden mesh, jeden neprůhledný materiál a jeden draw call na postavičku, nemění cache ani identitu tvarů a stojící postavičky dál nic nestojí. Celý model (A) se použije jen jako doplněk, např. pro velmi jemný pohyb trupu. B se prototypuje jen tehdy, pokud se C v Compatibility ukáže jako neproveditelné.

### Návrh C

1. Při stavbě tvaru (`person_model.gd`) se ke každému vrcholu zapíše do UV2 **část** (nic, levá/pravá noha, levá/pravá ruka) a **váha** (0–1; plynulý přechod u kyčle a ramene, sukně a dlouhý kabát s vlastní menší váhou, aby nohy nepronikaly látkou). Barvy zůstávají ve vertex colors. Barevné varianty atribut zdědí.
2. Postavičky dostanou jeden sdílený `ShaderMaterial` vizuálně shodný s `vertex_material()` (ověřeno pixelovým diffem s vypnutou animací). Vertex shader otáčí části kolem kyčle a ramene podle `instance uniform` (fáze, síla). Při síle 0 je výsledek stejný jako dnes.
3. Malý pomocník ve view (bez simulace) odvozuje fázi z **ujeté vzdálenosti po zemi** (ne z času) a sílu z rychlosti s krátkým náběhem a doběhem. Postavička ve vozidle, na lodi, přenášená prstem nebo teleportovaná nechodí. Parametr se zapisuje jen při změně, jen pro viditelné postavičky v blízkém LOD a jen při zapnutém 3D.
4. Produkční výchozí stav: přepínač v `RenderOptions` vypnutý; s vypnutým přepínačem se postavičky kreslí přesně dnešním materiálem a kódem.

Ověřit v pilotu: podporu `instance uniform` v Compatibility (PC s `opengl3`), shodu obrazu, stíny (vertex shader platí i ve stínovém průchodu), přechody LOD, pohled z očí a výkon při 20 a 90 postavičkách.

### VI-A pilot – výsledek po opravném kole 1 (větev `experiment/character-art-vi-animation`, přepínač výchozí vypnutý)

Stav bodů A–G z review nad `fa5f781`: **A dílem** (materiál jen pro jdoucí a oba stropy ano, generovaný shader přes API nejde, pixelový diff 0 nedosažen – viz níže), **B hotovo, C hotovo, D hotovo, E hotovo, F hotovo, G hotovo**.

**A. Walk materiál jen pro jdoucí postavičky, oba stropy.** Šablony v cache nesou vždy standardní `vertex_material()`; mesh má UV2 jen při zapnutém přepínači (`scripts/view3d/model_lod.gd:271`). Walk materiál dostává konkrétní instance jen po dobu chůze a doběhu v LOD 0/1, po dosednutí síly přesně na 0 se vrací standardní. Přepnutí LOD materiál obnoví při přiřazení (`scripts/view3d/model_lod.gd:598` → `scripts/view3d/world_view.gd:2672` `on_character_lod_switched`) a na LOD 2 ho shodí, takže nikdy nevisí na statické úrovni; cesta LOD 0→1→0 je krytá testem (pomocník kontroluje skutečný materiál instance, ne jen svůj příznak).

Sloty instance uniformů: sonda na Godotu 4.7.2 (`opengl3`) naměřila přesně chování zdroje (`drivers/gles3/storage/material_storage.cpp:2097`, alokace 16 slotů na instanci): 400 instancí s walk shaderem přeteklo desktopový limit 4096 položek se 144 chybami; odebrání materiálu 300 instancím sloty **neuvolnilo** (200 dalších chyb), zatímco jejich zničení ano (0 chyb). Proto má pomocník dva stropy (`scripts/view3d/person_walk.gd:41` současně animovaných 32 – nejbližší ke kameře vyhrávají, ostatní zůstávají statické bez chyb v logu; `scripts/view3d/person_walk.gd:45` odlišných instancí za života 48 z ≈64, které dovolí 16KB mobilní UBO, uvolňovaných při zapomenutí postavičky). Scéna s 90 jdoucími má v logu 0 chyb alokace (změřeno).

Generovaný shader přes `shader_get_code` se nakonec nepoužil, protože popsané API v Godotu 4.7 pro GDScript neexistuje: `material_get_shader` není vázané, `_get_shader_rid()` volané ze skriptu hlásí neexistující funkci a `inspect_native_shader_code()` vrací mimo editor `null` (ověřeno sondami). Zůstal ruční shader kopírující `vertex_material()` ve dvou variantách podle matte režimu (`scripts/view3d/world_view.gd:2641`). Pixelový diff síly 0 proti standardnímu materiálu s maskou modelu a stínu (pozadí z prázdného renderu): se stíny 7 612 B z 1 024 000 (maska 6 648 px, max. 33/255), bez stínů 6 563 B (maska 5 407 px, max. 18/255); zkouška otočení normály pro zadní plochy diff nezměnila (6 583/max. 25), změna `SPECULAR` 0,15↔0,5 také ne. Zbytek je rozdíl stínovací cesty vlastního shaderu proti generovanému kódu standardního materiálu v Compatibility; cíl 0 tedy bez generovaného shaderu nedrží a je to známé omezení pilotu. Vizuálně jsou oba rendery totožné.

**B. Chůze z DTO místo heuristik.** `PayloadPose` má nová čistě čtecí pole `walking` a `walk_phase` (`scripts/world_state.gd:137`, plněné v `read_payloads_run` z `scripts/cargo.gd:304` `is_walking_route()` a `scripts/cargo.gd:310` `walk_phase_now()`, tj. existující fáze trasy v krocích 0–2 z ujeté vzdálenosti). `walking` je pravda jen při skutečné chůzi po trase po zemi: dosednutí po `place()` (vlastní tween, ale žádná trasa – příznak nastaví jen `walk_to()`, `scripts/cargo.gd:328`, ruší `place()`/`lift()`), tažení prstem a výskok po ťuknutí uprostřed chůze ji vypínají, stejně jako vozidlo a opěry. Fáze končetin se odvozuje z `walk_phase` (`scripts/view3d/person_walk.gd:59`): krajní rozkročení při fázi 0/1, nohy se míjejí při 0,5/1,5 – tedy tělo (dosavadní pohup `|sin(phase·π|)`) vrcholí, když nohy procházejí pod tělem, což je přirozené a s animací končetin nepůsobí přehnaně (poskok samotný se neměnil). Fáze v DTO přežívá změnu dress/stylu, LOD 2 i skrytí v pohledu z očí; parametry se aplikují už při přiřazení meshe/materiálu po přepnutí LOD. Při ztrátě `walking` (nástup, tažení, výskok i běžný konec chůze) zvolen jednotný doběh síly ≈0,22 s do přesné nuly a návrat standardního materiálu: bez skoků pózy, krátký, a při dosednutí/odnesení končetiny plynule povolí místo zamrznutí v kroku.

**C. Práce každý snímek.** Stojící postavička bez stavu pomocníka nestojí nic navíc: view ji přeskočí jedním testem před přeskočením nezměněného klíče, stav vzniká jen pro jdoucí/dobíhající, pomocník se vytváří líně, `Time.get_ticks_msec()` se bere jednou za sync a delta se předává jedinou hodnotou. LOD 1 má nyní faktor 1,0 (0,65 GPU cenu nesnižoval a na hranici dělal skok amplitudy). Zápisů je jediná hodnota `walk_swing` (síla × cos fáze) posílaná jen při změně nad epsilon 0,0005 a při doběhu vynucená přesná 0,0. Výsledek v měření níže: 90 stojících se zapnutou animací je v P50 v šumu proti vypnuté.

**D. Přepínač za běhu.** Změna `person_walk_animation` za běhu zahodí a znovu vytvoří živé modely postaviček jako změna stylu a vyčistí pomocníka i sloty (`scripts/view3d/world_view.gd:2177`); u `still_character()` (pevný LOD 0 bez LOD přepínání) se walk materiál rovněž aplikuje jen za chůze – ověřeno integračním testem.

**E. Testy.** Jednotkové kontroly pomocníka (DTO fáze a passing fáze, nulový stav u stojící, materiál/slot životní cyklus, LOD 2 a skrytí, životní budget 48) a integrační scénář přes skutečný `WorldView` v `tests/character_lod_checks.gd`: přepnutí za běhu, chůze → LOD 2 → zpět a LOD 0→1→0, výskok uprostřed chůze, `place()`, přirozené zastavení (síla přesně 0, standardní materiál, smazaný stav), strop 32 s nejbližšími, odstranění sesortováním slotu, `still_character` cesta, vypnutí za běhu a reset generace odděleně. `person_cache_bytes` přes `mesh_bytes` počítá UV2 i ve variantách (`scripts/view3d/model_lod.gd:555`). Profil `UI` PASS, sada `view` PASS (5 482 kontrol), `Full` před předáním PASS (10 712 kontrol).

**F. Měření celého snímku (windowed `opengl3`, fixture `regular` z `experiments/view3d/`, kamera v herním nadhledu, A/B/B/A, první snímky segmentů zahojeny, časování z mikrosekund). Naměřeno:**

| scéna | P50 off→on | P95 off→on | kreslicí volání | trojúhelníky | video paměť |
|---|---|---|---|---|---|
| 20 jdoucích | 3,66→3,83 ms | 3,9–5,3→4,3–4,7 ms | 654 = 654 | 625 703 = 625 703 | 105 642→105 982 KB (+340) |
| 90 jdoucích | 7,83/8,21→8,43/8,41 ms | 8,4/8,9→9,4/8,9 ms | drift scény, nesrovnatelné | drift scény, nesrovnatelné | 108 864→109 437 KB (+573) |

Směr rozdílu P50 u 90 jdoucích je konzistentní přes obě kola A/B/B/A (+0,2 až +0,6 ms), u 20 je v šumu (±0,15 ms); odpovídá CPU rozdílu synchronizace z headless měření (90 jdoucích 0,96→1,24 ms na sync, 90 stojících 0,78→0,82 ms v šumu). Draw calls a trojúhelníky u 20 jsou shodné; u 90 postavičky během segmentů odcházejí z rámu, takže počty mezi segmenty driftují a nejsou důkazem. Video paměť roste opakovaně o UV2 nahrané do použitých variant (shoda obou on-kol). Neaktivní 3D (2D mapa, bez synců): P50 5,9–6,0 ms v obou stavech – žádná práce animace. Cache: 9 šablon 392 172→432 388 B tvarů, `person_cache_bytes` 700 488→780 920 (UV2 ve variantách i tvarech, 8 B/vrchol); počty vrcholů/trojúhelníků beze změny. **Odhad:** strop paměti při plné cache 540 variant = 8 B × vrcholy varianty (CPU pole sdílí tvar).

**G. Ukázky.** Detailní záběry zepředu/boku/3-čtvrtin, přechod stání→chůze→stání, zimní a šaty zůstávají na prázdné rovině; nadhled, skupina a srovnání statický × animovaný vedle sebe jsou nově v herním světě fixture `regular` se skutečným osvětlením. Varianta kroku ≈0,28 m (jen nástroj, swing přepočten z projeté vzdálenosti se stejnou DTO fází jako referencí kadence) má záběry z boku, v nadhledu a ve skupině proti dnešních 0,44 m. Vše v `%TEMP%\vlacky-cha6-media\video\` (MP4 + GIF: `walk-front`, `walk-side`, `walk-threequarter`, `walk-start-stop`, `walk-dress`, `walk-winter`, `walk-overhead`, `walk-group`, `walk-variant-side`, `walk-variant-overhead`, `walk-variant-group`), statické srovnání `frames\ab-compare.png`, žebřík `frames\lod0.png`–`lod2.png` (LOD 1 nyní se stejným švihem jako LOD 0; vzdálenosti 1,9 m/10 m/28 m na 640×400) a `contact-board.png` (18 looků × léto/zima v maximálním kroku). Nástroj `tools/character_walk_capture.gd` má režimy `--fixture`, `--variant-side`, `--measure-frame`, `--contact`, `--ab-only`, `--lod-ladder`, `--measure`.

**Krok/kadence (beze změny rozhodnutí pilotu, stále otevřená otázka).** Herní rychlost 1,4 m/s, krok 0,44 m sladěný s 2D kolébáním, kadence ≈3,2/s, klouzání chodidla ve středu kontaktu +46 % rychlosti země; varianta 0,28 m dává kadenci 5,0/s a klouzání ≈15 % (měřící tabulka v předchozí verzi této sekce / ukázky výše). Čistý kompromis bez kluzu při dané rychlosti a délce nohy 0,145 m neexistuje; herní rychlost se neměnila.

**Rizika a neověřené body:** Android Compatibility: limit UBO je na mobilu těsný (proto oba stropy; přesné chování GLES3 ovladačů a uvolnění slotu při zničení instance na hardware mimo PC neověřeno), stínový alpha-scissor workaround pro PowerVR se na ruční shader nepřenáší (ruční shader ho nemá – shadowcompatibility hlídkování `is_opaque` na `ShaderMaterial` neplatí; na PC stíny sedí, na PowerVR nutné ověřit na tabletu); pixelová shoda se standardním materiálem není bitová (viz A); přímá cesta `person_model.build()` atribut nenese; přepnutí přepínače za běhu sice modely znovu vytvoří, ale během přestavby může na ≤1 sync chybět payload (test hlídá); funkce zůstává výchozím nastavením vypnutá a `CHANGELOG.md` se neměnil.
