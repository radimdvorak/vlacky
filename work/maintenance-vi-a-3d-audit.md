# Maintenance VI-A – audit 3D práce během 2D pohledu

2026-12-09, statická analýza kódu (bez spuštění Godotu, bez měření). Revize `174523ce` (0.32.0), větev `relay/jsi-pracovn-agent-v-repozit-i-vl-ky-godo-2`. Zdroj zadání: [PLAN.md](../PLAN.md) oddíl Maintenance VI. Cenové údaje níže jsou jen řádové odhady z počtu operací, **ne měření**; počet volání není důkaz ceny.

## 1. Závěr

- **Vykreslování 3D je při 2D skutečně vypnuté.** `SubViewport` má `UPDATE_DISABLED`, kontejner je skrytý a 3D svět žije ve vlastním `own_world_3d`; hlavní okno nemá 3D kameru.
- **Hlavní 3D smyčka v 2D neběží.** `ViewMode._process` i `_input` končí hned na `mode == MAP`; `WorldView.sync()`, `update_live()` (komínový a lokomotivní kouř), `ModelLOD.update()`, pozice vozidel/postaviček, kamera, sníh ani přestavba se v 2D nevolají. Shoduje se to s měřením v [cpu-cost.md](cpu-cost.md) (sloupec „Mapa 2D“: `WorldView.sync()` a řadič „–“).
- **Přesto 3D strom není úplně idle.** Dva uzly mají vlastní `_process` nezávislý na režimu (`lamp_lighting.gd`, `static_lamp_light.gd`), weather posílá váhu 3D sněhu a rozehraná stavba stínových masek může doběhnout už ve 2D. Jsou to ale malé nebo jednorázové položky.
- **Žádný staticky prokázaný drahý periodický 3D provoz v 2D.** Největší kandidát (`LampLighting._process`) je řádově µs–desítky µs na snímek a jeho přínos po vypnutí bude pod šumem; bez měření nemá smysl do produkce zasahovat.
- **Návrat do 3D je zajištěný a nesmí se „optimalizovat“ naslepo:** strukturální změny řeší podpis přestavby + `generation`, živý stav první `sync()`. Vypuštění kterékoli z těchto cest hrozí ztrátou změny světa nebo dlouhým zamrznutím při návratu.

## 2. Co je při 2D vypnuté (důkazy)

| Mechanizmus | Stav v 2D | Důkaz |
|---|---|---|
| Vykreslování 3D viewportu | `render_target_update_mode = UPDATE_DISABLED` | `scripts/view3d/view_mode.gd:330` |
| Viditelnost 3D obrazu | `container.visible = false`, `SubViewportContainer.stretch = false` | `scripts/view3d/view_mode.gd:328`, `:186` |
| 2D kresba při 3D | `canvas_cull_mask = OVERLAY_BIT`; v 2D zpět `ALL_LAYERS` | `scripts/view3d/view_mode.gd:334` |
| Izolace 3D světa | `viewport.own_world_3d = true`, kamera je aktuální jen v tomto viewportu | `scripts/view3d/view_mode.gd:190`, `scripts/view3d/world_view.gd:310` |
| Procesy řadiče | `_process` a `_input` hned `return` při `mode == MAP` (a při `preparing`) | `scripts/view3d/view_mode.gd:569–570`, `:788–789` |
| Existence 3D vůbec | `ViewMode` se vytváří líně až při prvním vstupu do 3D | `scripts/main.gd:3928–3933` |
| `WorldView.sync`, kamera, LOD, sníh | volané jen z 3D `_process` (a z `rebuild` při přípravě) | `scripts/view3d/view_mode.gd:573–598`, `:704–710` |
| Komínový a lokomotivní kouř | jen přes `update_live`, tedy z 3D smyčky | `scripts/view3d/world_view.gd:408–420` |
| Zpracování uzlů 3D stromu | `process_mode` se nikde nemění; `SubViewport` uzly nezastavuje, takže vlastní `_process` běží dál | žádný `process_mode` v `scripts/`; viz tabulka níže |

Před prvním vstupem do 3D neexistuje žádný 3D strom ani `ViewMode`, takže „3D práce během 2D“ je nulová. Cena vzniká až po prvním otevření 3D a přetrvává do konce hry.

## 3. Kandidáti (co v 2D doopravdy běží)

„Režim“ = kdy se to děje: každý snímek / při přepnutí / při změně světa / jednorázově. „HYPOTÉZA“ = navržená úprava, která není implementovaná ani změřená.

| Subsystém | Režim | Co a jak často běží | Důkaz | Klasifikace | Odstranitelná část (HYPOTÉZA) | Riziko | Levné měření |
|---|---|---|---|---|---|---|---|
| `LampLighting._process` | každý snímek po prvním 3D | kontrola večera; každých 0,25 s výběr až 4 reflektorů: průchod všech lamp, vzdálenosti, sort, přepnutí `light_energy`/`visible`; existuje jen ve světě s lampami | `scripts/view3d/lamp_lighting.gd:134–171`; vznik `scripts/view3d/world_view.gd:654–662`; hybridní statické světlo `lamp_lighting.gd:67–71` | **skutečně zbytečná režie** (malá) | `set_process(false)` v MAP, `true` při návratu; stav reflektorů se stejně přepočítá v 3D | návrat: max. 1 snímek se starou volbou světel (neviditelné, dokud se 3D neukáže); žádná ztráta světa | sonda kolem `_process` + A/B `set_process(false)` v MAP na A7/G73, svět s mnoha lampami; očekávaný rozdíl < 1 ms |
| `StaticLampLight._process` | každý snímek po prvním 3D | jediné `camera.cull_mask |= STATIC_LAYER` | `scripts/view3d/static_lamp_light.gd:341–342` | **skutečně zbytečná režie** (neměřitelná) | vypnout v MAP stejně jako předchozí řádek | žádné; maska se nastaví při návratu | stejná sonda; rozdíl pod rozlišením měření |
| Weather – 3D sníh | každý snímek, jen když sněží a 3D už bylo otevřené | `_spatial_snow.set_weight(0.0)` v 2D (nastaví alfa a `visible`); 2D déšť/mlha musí běžet dál | `scripts/weather.gd:85`; 3D obdoba `:38–45`; volání `scripts/view3d/view_mode.gd:708–710` | **skutečně zbytečná režie** (neměřitelná) | váhu nastavit jen při přepnutí, ne každý snímek | žádné | není potřeba měřit; kontrola testem, že po návratu sníh naskočí |
| `GroundShadows.build_later` | jednorázově, ale přes mnoho snímků; může dobíhat ve 2D | po stavbě/večeru se masky počítají po 10ms dávkách + 3 pracovní vlákna; na Moto G73 velký svět ~1,2 s ([maintenance-audit.md](maintenance-audit.md)); po přepnutí do 2D pokračuje, dokud nedoběhne | `scripts/view3d/ground_shadows.gd:64–71`, `:148–153`, `:207–216`, `:265–278`, `:325–330`; start `scripts/view3d/world_view.gd:677–679`, `scripts/view3d/view_mode.gd:295`, `scripts/view3d/world_view.gd:1868` | **účelné předpočítávání** (masky pro rychlý návrat), ale s dojezdem v 2D | HYPOTÉZA: pozastavit sliced stavbu v MAP a dokončit ji při vstupu do 3D | masky by na návratu chyběly → jejich dávkové doplnění (pop-in), ne dlouhé zamrznutí; nesmí se ztratit změna večera | logovat režim u každé dávky a čas do `pending == false`; A/B pozastavení vs. dojetí a první 3D snímky |
| `apply_shadows` při přepnutí do 2D | při každém přepnutí režimu | `_style` všech stínových dlaždic (stovky u velkého světa), průchod `static_root` kvůli fake blobům, `refresh_sun` | `scripts/view3d/view_mode.gd:288–295`, `:346`; `scripts/view3d/world_view.gd:1776–1779`; `scripts/view3d/ground_shadows.gd:462–481` | **skutečně zbytečná režie** (jednorázová, malá) | HYPOTÉZA: v MAP přeskočit stylování dlaždic i fake blobů; při návratu je `apply_shadows` volán znovu | žádné viditelné; kdyby se přeskočil i návratový call, masky by měly staré parametry | sonda kolem `apply_shadows` při přepnutí; počet dlaždic a dětí `static_root` |
| `_refresh_cab_picker` + `_resize` při přepnutí do 2D | při každém přepnutí režimu | čte všechny pose vozidel/lodí/postaviček, synchronizuje skrytý picker, počítá layout a mění velikost 3D render targetu, i když je vypnutý | `scripts/view3d/view_mode.gd:349`, `:458–482`, `:1054–1061` | **skutečně zbytečná režie** (jednorázová; část je nutná pro skrytí ovládání) | HYPOTÉZA: v MAP jen skrýt ovládání, picker sync a resize odložit na vstup do 3D | pokud se přeskočí i skrytí tlačítek, zůstanou nad mapou; picker se při návratu stejně plní znovu | sonda kolem `_refresh_cab_picker` a `_resize`; vizuální kontrola 2D po přepnutí |
| `_prepare` při vstupu do 3D z 2D | jednorázově, 0,3–0,5 s na tablet | inkrementální stavba světa po 14ms dávkách **ještě při viditelném 2D** pod hláškou „Připravuji 3D krajinu…“ (stavba ~0,3–0,4 s, první vstup ~0,5 s; [3d-preparation.md](3d-preparation.md)) | `scripts/view3d/view_mode.gd:358–382`; `scripts/view3d/world_view.gd:451–686`, `:715–721` | **účelné předpočítávání** (bez něj by vstup zamrzl) | nic rušit; případně jen zkrátit dávky | zrušení → dlouhé zamrznutí při návratu; ztráta změny světa nehrozí | měřit jen dobu do zobrazení a nejdelší dávku (už existuje `longest_slice_ms`) |
| Změny světa ve 2D – oznámení | při každé diskrétní editaci | `WorldState.notify_edited` → `_on_edited` nastaví jen `_geometry_dirty = true`; žádná geometrie se nepočítá | `scripts/world_state.gd:220–224`; `scripts/view3d/world_view.gd:1638–1639` | **nutná režie** (minimální) | žádná; případně ignorovat oznámení, která nemění podpis, ale to už dělá `needs_build` | ztráta změny světa, kdyby se příznak přestal sbírat | test: po editaci ve 2D se při vstupu do 3D změní svět |
| Držený 3D svět a cache | celou dobu po prvním 3D | starý `static_root`, vozidla, postavy, stínové textury, modelové cache a render target zůstávají v paměti; po resetu/novém světě ve 2D se uvolní až při příští přestavbě | `scripts/view3d/world_view.gd:456–470` (release jen při `rebuild`); cache `scripts/view3d/model_lod.gd:276–299` | **účelné předpočítávání** pro rychlý návrat; **u resetu světa ve 2D zbytečná paměť** | HYPOTÉZA: při změně `generation` v MAP uvolnit modelové cache a starý 3D strom (stejně se musí přestavět) | uvolňování nesmí zatížit 2D snímek (dělat po částech); jinak jen pomalejší první vstup, který je po resetu stejně nutný | měřit `Performance.MEMORY_STATIC`/video paměť před prvním 3D, po stavbě, ve 2D a po resetu ve 2D |
| `wobble_snowman` tween | jednorázově po ťuknutí, max 1,1 s | tween běží i po přepnutí do 2D, ale skončí sám | `scripts/view3d/world_view.gd:399–402` | **skutečně zbytečná režie** (neměřitelná) | rušit tween při přepnutí | žádné (sněhulák se jen přestane kývat) | není potřeba |

### Co naopak v 2D neběží (ověřeno call-graph)

`WorldView.sync()` a s ním vozidla, lodě, náklad, brány, depa, hřiště, zahrady a výhybky; `update_live()` a kouř; `ModelLOD.update()` (LOD, HLOD, stromy, tenké dávky); `ForestHLOD`; kamera, frame guard, sníh; `Scenery.sync_*`; `Infrastructure.sync_gates`; prostředí, mlha, slunce a materiály (mění se jen v `sync`/`_sync_environment`). Modelové cache se jen drží v paměti, nic nestaví.

## 4. Přepnutí režimu a dohánění při návratu

**3D → 2D** (`scripts/view3d/view_mode.gd:298–350`):
1. `figure_move.clear()`, zavření pickeru, zrušení dotyků.
2. `container.visible = false`, `viewport.render_target_update_mode = UPDATE_DISABLED`, `canvas_cull_mask = ALL_LAYERS`.
3. `weather.set_spatial_view(false, …)` – 2D počasí zpět nad svět, 3D sníh skrytý.
4. Obnovení 2D kamery z `_view_before`, `call_group("cargo_culled_figures", "redraw_after_cull")` (návrat O1), `toolbar.set_view(MAP)`.
5. Jednorázově `apply_shadows`, `_update_camera(0)` (v MAP hned `return`), `_refresh_cab_picker` + `_resize`, `frame_guard.restart`.
6. **`view.sync()` se nevolá** – 3D svět zamrzne ve stavu posledního 3D snímku. To je správně, protože není vidět, a šetří to práci.

**2D → 3D** (`scripts/view3d/view_mode.gd:298–350`, `:358–382`):
1. Pokud `view.needs_build(state)` (podpis nebo `generation`), nejdřív `_prepare`: hláška, dvě čekací snímky, `incremental_build = true`, stavba po 14ms dávkách, pak `set_mode`.
2. `set_mode` znovu ověří `ensure_built(state, true)` (podpis), uloží 2D kameru, nastaví `_focus`/`_distance` z bounds, zapne viewport (`UPDATE_ALWAYS`), `canvas_cull_mask = OVERLAY_BIT`, `weather.set_spatial_view(true, …)`.
3. První 3D `_process` volá `view.sync()` – dožene živý stav: pozice vozidel/lodí/postaviček, náklad, brány, depa, hřiště, zahrady, výhybky; `update_live`; kameru; `model_lod.update(..., _snap = true)` (první průchod je force, ale dál dělený po 4 ms); `sync_spatial_snow`.
4. `apply_shadows` a případný `ground_shadows.refresh` (nový večer = dávková stavba na pozadí).

**Změny světa provedené ve 2D se promítnou takto:**
- **Strukturální změny** (koleje, silnice, les, potoky, chodníky, jezera, krajina, sezóna, Vánoce, mosty, značení, stanice, stavby, přejezdy, výhybky, render options) jsou v `WorldView.signature()` (`scripts/view3d/world_view.gd:1660–1677`); `needs_build` při vstupu pozná rozdíl a spustí přestavbu.
- **Nový/prázdný svět** zvyšuje `world_state.generation` (`scripts/main.gd:5142`); `rebuild` podle `generation` uvolní modelové cache a staré payloady (`scripts/view3d/world_view.gd:456–470`).
- **Živý stav** (večer, počasí, polohy, otevřené brány, výhybky, houpačky, kolotoč, náklad) v podpisu není a dohání ho první `sync()`; vzhled postav a vánoční tvary se dorovnávají po malých dávkách (`prepare_person_shapes`, 2,5 ms) – starý mesh zůstává, dokud nejsou hotové všechny LOD.
- **Co se nesmí ztratit:** `_geometry_dirty` se nesmí zahodit bez ověření podpisu; `generation` se nesmí ignorovat; `sync()` se nesmí přeskočit při prvním 3D snímku. Jinak hrozí, že se ve 2D postavená kolej/stanice ve 3D neobjeví, nebo že se vozidla objeví na starých pozicích.

## 5. Co doporučuji změřit (levné, jedna session)

Pořadí podle poměru přínos/riziko; vše nejdřív na A7 a G73 v běžném světě s lampami:

1. **Census + sonda v 2D mapě:** počet lamp (`lamp_lighting.entries.size()`), stínových dlaždic (`ground_shadows.nodes.size()`), dětí `static_root`; sonda kolem `lamp_lighting._process` a `static_lamp_light._process`; 8 s 2D mapa před prvním 3D a po něm. Pokud je rozdíl < 1 ms, jsou řádky 1–3 tabulky pod šumem a nemá smysl je měnit.
2. **Dojezd stínových masek:** ve 3D přepnout večer, hned přejít do 2D; logovat `pending`, počet dávek a wall time do konce; potom A/B s pozastavením v MAP a porovnat první 2–3 snímky po návratu (pop-in vs. plynulost).
3. **Jednorázové náklady přepnutí:** sonda kolem `apply_shadows` a `_refresh_cab_picker`/`_resize` při 2D ↔ 3D na velkém světě; cílem je zjistit, zda některá z nich nepřekračuje ~1–2 ms (jinak je optimalizace zbytečná).
4. **Paměť po resetu světa ve 2D:** `Performance.MEMORY_STATIC` a video paměť před prvním 3D, po stavbě, ve 2D a po resetu; rozhodnout, zda se vyplatí uvolnit starý 3D strom při `generation` změně.

Teprve výsledky rozhodnou, zda se některá HYPOTÉZA implementuje. Staticky žádná z úprav neslibuje velký zisk a některé (pozastavení masek, uvolnění stromu) mohou zhoršit první snímek po návratu.

## 6. Neověřené body

- Bez běhu Godotu: všechny závěry jsou z kódu; chování `SubViewport` s `UPDATE_DISABLED` (uzly dál dostávají `_process`, ale nic se nevykresluje) je odvozené z vlastností Godotu, v tomto úkolu neměřené.
- Nezměřený počet lamp, dlaždic ani dětí `static_root` v typickém a velkém světě; tabulka proto neuvádí konkrétní ms.
- Neověřené na tabletu/telefonu: skutečná cena `lamp_lighting._process` a jednorázových přepnutí; paměťová stopa drženého 3D světa.
- Nehodnoceno, zda se vyplatí vypínat 3D strom při dlouhém 2D hraní (riziko pomalejšího návratu a shader kompilace); to je rozhodnutí až po měření.
