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

### VI-A pilot – výsledek (větev `experiment/character-art-vi-animation`, výchozí stav přepínače vypnutý)

**Ověření `instance uniform` v Compatibility: funguje.** Sonda se dvěma instancemi jednoho `ShaderMaterial` (windowed `--rendering-driver opengl3`, Godot 4.7.2, RTX 4060 Laptop) ukázala, že `set_instance_shader_parameter` deformuje jen nastavenou instanci a UV2 se ve vertex shaderu čte správně. V režimu `--headless` se v tomto nastavení nikdy nevykreslí snímek (`frame_post_draw` se neemitne), takže pixelové důkazy běží windowed jako u ostatních zachytávacích nástrojů; headless testy dál ověřují jen aritmetiku a pole meshe.

**Implementace (přístup C podle návrhu výše):**

- Atribut části se peče při stavbě tvaru do UV2 (`scripts/view3d/person_model.gd:37` kódy částí 1/2 nohy, 3/4 ruce, 5/6 sukni/kabát podle znaménka z; váhy v `scripts/view3d/person_model.gd:110`). Pivoty jsou společné pro všechny looky (kyčel y 0,145 při z ±0,054; rameno y 0,30 při z ±0,085) a jsou jako konstanty i v shaderu. Šaty a dlouhý kabát dostávají vlastní menší váhu (max. 0,45) dělenou podle strany, aby nohy nepronikaly látkou (`scripts/view3d/person_model.gd:104` pole `walk`, tvar ho nese jen při zapnutém přepínači, `scripts/view3d/person_model.gd:273`).
- Varianty atribut sdílejí bez nových kopií a beze změny klíčů cache: `variant(colour, with_walk)` zapíše UV2 jen na vyžádání (`scripts/view3d/person_model.gd:182`). Přepínač (`scripts/view3d/render_options.gd:52`, výchozí `false` ve všech profilech) čte stavba tvaru i šablona (`scripts/view3d/model_lod.gd:329`, `scripts/view3d/model_lod.gd:337`); změna přepínače zahodí tvary i varianty a nechá je líně přestavět. Při vypnutém přepínači je cesta doslova dnešní: stejný materiál, žádné UV2 v meshi, žádná práce pomocníka navíc. LOD 2 atribut ani walk materiál nikdy nedostane (`scripts/view3d/model_lod.gd:271`).
- Jeden sdílený `ShaderMaterial` (`scripts/view3d/world_view.gd:2580`, kód shaderu `scripts/view3d/person_walk.gd:42`) kopíruje `vertex_material()` (vertex color albedo, roughness 0,95, specular podle matte režimu) a ve vertex shaderu otáčí části podle instance uniform `walk_phase`/`walk_strength`. Při síle 0 je geometrie původní mesh. Pixelový diff renderu téže pózy (sila 0 × `vertex_material()`, LOD 0, 640×400): 7 609 z 1 024 000 bytů se liší (0,74 %), maximální rozdíl kanálu 33/255, vzorky barev kůže/torsa/vlasů v řádu jednotek procent – na pohled totožné, ne bitově identické (zbytek je shader cesta Compatibility; změna `SPECULAR` 0,15↔0,5 výsledek nehýbe). Stín deformaci respektuje (stejný vertex shader běží ve stínovém průchodu; viditelné na ukázkách).
- Pomocník chůze jen ve view (`scripts/view3d/person_walk.gd:160`, napojen z `scripts/view3d/world_view.gd:2275` před přeskočením nezměněných klíčů). Fáze roste jen z ujeté vzdálenosti po zemi mezi synchronizacemi (2D jednotky × `SCALE` 0,02 × měřítko pózy), nikdy z času; síla následuje rychlost s náběhem ≈0,33 s a doběhem ≈0,22 s, takže při zastavení končetiny doběhnou do neutrálu a stojí. Nechodí postavička ve vozidle (`owner_id`), na lodi/opěře (`support_kind` deck/station/pier/boat), přenášená ani přemístěná skokem (vzdálenost nad 0,6 m nebo rychlost nad 4,2 m/s mezi syncy jen přesune kotvu) a skákající po ťuknutí (není `moving`). Stav se uklízí při odstranění a výměně modelu (`scripts/view3d/world_view.gd:2209`, `scripts/view3d/world_view.gd:2315`) a při resetu světa v přestavbě (`scripts/view3d/world_view.gd:509`). Parametry se zapisují jen při změně a jen u viditelných postaviček v animujícím LOD; skrytá postavička pohledu z očí fázi sleduje, ale nic nezapisuje. Simulace, `PayloadPose`, poloha ani orientace se nemění.

**Krok a kadence (rozhodnutí pilotu, otevřená otázka pro uživatele).** Skutečná rychlost chůze je 70 × 0,02 = 1,4 m/s při výšce ≈0,56 m (tedy 2,5 výšky/s) a délce kyčle k chodidlu 0,145 m. Pilot drží krok 0,44 m (`scripts/view3d/person_walk.gd:23`), tedy stejný jako dosavadní 2D kolébání (`WALK_STRIDE` 22 jednotek), kadence ≈3,2 kroku/s, amplituda nohy 0,52 rad. Čistý kompromis bez klouzání neexistuje:

| krok | kadence | noha v kontaktu (střed) | průměrné klouzání kroku |
|---|---|---|---|
| 0,44 m (pilot) | 3,2/s | +0,65 m/s dopředu (46 % rychlosti země) | 67 % |
| 0,34 m | 4,1/s | +0,42 m/s (30 %) | 58 % |
| 0,24 m | 5,8/s | ≈0 (1 %) | 40 % |
| 0,20 m | 7,0/s | −0,26 m/s (noha táhne zpět) | 28 % |

Krátký krok bez kluzu znamená zbrklou kadenci 5,8 kroku/s; delší krok klidnější rytmus, ale chodidlo v kontaktu znatelně klouže dopředu. Nohy jsou tuhá kyvadla bez kolene, takže v krajních polohách chodidlo levituje ≈0,02 m nad zemí. Herní rychlost se neměnila. **Otázka pro uživatele: přijmout klouzání u klidné kadence 0,44 m, nebo zvolit kratší krok (≈0,24–0,28 m) s vyšší kadencí, případně menší amplitudu?** Posouzení z ukázek níže.

**LOD (ověřeno měřeným žebříkem, ne předpokladem).** LOD 0 plná chůze, LOD 1 síla ×0,65 při stejné fázi, LOD 2 statický bez atributu (`scripts/view3d/person_walk.gd:125`). Fáze je společná pro všechny úrovně, takže přepnutí ani pohledu nezpůsobí skok fáze (síla se při přechodu LOD0↔LOD1 změní, na herní vzdálenosti pod prahem LOD1 neviditelné). Na zachytávacím viewportu 640×400, fov 45: LOD 0 do ≈1,9 m, LOD 1 od ≈10 m, LOD 2 od ≈28 m (prahy jsou pixelové 70/25 px z `model_lod.gd`, vzdálenosti tedy závisí na rozlišení).

**Měření (PC, naměřeno nástrojem `tools/character_walk_capture.gd --measure`, stejná scéna vypnuto/zapnuto, střídání on/off/on/off):**

- Cache: 9 reprezentativních šablon (looky 0, 2, 6 × LOD): vrcholy 5 241 a trojúhelníky 8 223 v obou stavech beze změny; zapnutý stav přidává UV2 40 216 B ve variantách a stejných 40 216 B v cachovaných tvařech (392 172 → 432 388 B součet `ShapeSink.bytes()`), tj. přesně 8 B/vrchol. Draw calls zůstávají 1 na postavičku (jedna plocha, jeden sdílený materiál); video paměť roste o UV2 nahrané do každé varianty meshe (naměřeno 40 216 B na 9 variant; odhad stropu cache 540 variant ≈ 8 B × vrcholy, CPU strana sdílí pole tvaru).
- Čas synchronizace (`view.sync()` CPU, headless): stojících 90 postav P50 0,78–0,84 ms vypnuto × 0,94–0,97 ms zapnuto (+≈0,15 ms, tj. ≈1,7 µs/postavu, bez zápisů); jdoucích 90 postav P50 0,91–0,95 ms × 1,13–1,15 ms (+≈0,2 ms při 10 080 záznamech parametrů na 120 synců). U 20 postav jsou rozdíly v šumu (±0,04 ms). Špičky P95 ≈6–7 ms v obou stavech pocházejí z jiné periodické práce synchronizace a od sebe se nerozlišují. Úplný čas snímku včetně renderu měřen nebyl (headless nevykresluje); strukturálně se kreslení nemění (stejné trojúhelníky, draw calls i materiálové přiřazení mimo UV2 a vertex deformaci). Neaktivní 3D pohled pomocníka nikdy nepustí – volá se jen z `_sync_payloads`.
- Testy: nové kontroly v `tests/character_lod_checks.gd` (vypnutý přepínač = shodný mesh a materiál, počty vrcholů/trojúhelníků, UV2 části a váhy vč. sukni, LOD2 bez atributu, stojící postavička bez zápisů, fáze ze vzdálenosti ne z času, vozidlo/opora/teleport, doběh do neutrálu, kontinuita fáze přes LOD, skrytá postavička, úklid stavu, přepnutí přepínače). Profil `UI` a sada `view` prošly, `Full` před předáním: 10 697 kontrol, 0 selhání (včetně sady `view` 5 467 kontrol).

**Ukázky (temp, ne repozitář):** `%TEMP%\vlacky-cha6-media\video\` – `walk-front`, `walk-side`, `walk-threequarter`, `walk-overhead`, `walk-start-stop`, `walk-dress`, `walk-winter`, `walk-group` (každá MP4 + GIF), dále `frames\ab-compare.png` (animovaná × statická táž póza), `frames\lod0.png`/`lod1.png`/`lod2.png` a `contact-board.png` (všech 18 looků × léto/zima v největší fázi kroku, LOD 0 – bez trhání na kyčlích, ramenou ani lemech). Snímkové sekvence jsou v `frames\`, nástroj `tools/character_walk_capture.gd` (režimy `--measure`, `--contact`, `--ab-only`, `--group-only`).

**Rizika a neověřené body:** Android Compatibility (GLES3 ovladače mobilů, chování instance uniformů a stínové cesty mimo PC) není ověřené; výtvarně doladěné a zkontrolované jsou jen look 0 (C), šaty (look 2) a zimní look 0 – ostatní looky prošly jen kontaktní tabulí; sukně/kabát mají váhy generické, jemné doladění lemů u jednotlivých looků může chtít úpravu amplitudy; přímá cesta `person_model.build()` (referenční/testovací, ne produkční cache) atribut nenese a `pack_meshes` UV2 nezachovává – produkční cesta přes tvary ano; přepnutí přepínače za běhu vymění šablony, ale živé instance si nový materiál vezmou až při změně LOD/stylu; funkce zůstává ve výchozím stavu vypnutá, `CHANGELOG.md` se neměnil.
