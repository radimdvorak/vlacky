# Character Art VI – animace človíčků

Experimentální větev `experiment/character-art-vi-animation` z `da2e435` (0.35.0). Animace jsou ve výchozí konfiguraci **vypnuté**; nic z toho není ve vydání.

## VI-A – architektura a výtvarný pilot chůze

### Výchozí stav (zjištěno na `da2e435`)

- Človíček je **jeden sloučený `ArrayMesh` s vertex colors a jeden sdílený materiál** `view.vertex_material()` (`scripts/view3d/person_model.gd:6`), tedy jeden draw call. Barevné varianty jsou samostatné meshe v cache tvarů a variant (`look × LOD × dress`, LRU strop 540, `scripts/view3d/model_lod.gd:62`).
- LOD jen vyměňuje `mesh` jediného `MeshInstance3D` (`model_lod.gd:563`); hranice postaviček `CHARACTER_MEDIUM` 25 a `CHARACTER_NEAR` 70 (`model_lod.gd:11`).
- Polohu nastavuje `WorldView._sync_payloads()` (`scripts/view3d/world_view.gd:2134`). Postavičky s nezměněným `PayloadKey` se přeskočí (`world_view.gd:2264`), takže stojící postavičky dnes nestojí každý snímek nic.
- Pohled z očí skrývá vlastní model přes vrstvu 2 (`_apply_subject`, `world_view.gd:2305`); kamera používá `figure_frame()` bez výskoku.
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
