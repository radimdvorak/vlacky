# Maintenance – Zmrazené referenční úlohy T1–T4 a protokol měření

**Referenční revize „před“:** `4bca66f8c7980eb3352a5833294e97515e835dec` (`main` @ vydání `0.30.0`, zachovaná beze změny)
**Datum zmrazení:** 2026-12-07 (před změnami instrukcí Maintenance II-B a testů Maintenance II-C)

Tento dokument definuje neměnná zadání, vstupy a akceptační kritéria pro objektivní srovnání efektivity AI před údržbou a po ní. Všechny měřicí běhy se provádějí v **izolovaných dočasných worktree**, jejichž změny se **neslučují** do `main` ani do údržbových větví.

---

## 1. A/B měření samotných instrukcí (izolovaný efekt Maintenance II-B)

- **Cíl:** oddělit přínos zštíhlených instrukcí (`AGENTS.md`, `CLAUDE.md`, `docs/dev/*`, `ARCHITECTURE.md`, `work/INDEX.md`, `work/ai-workflow.md`) od pozdějších změn kódu a testů.
- **Podmínky:**
  - Obě varianty (**A = instrukce z `4bca66f`**, **B = instrukce po Maintenance II-B**) běží nad **identickým produkčním kódem a identickým `tests/run.ps1`** (revize `4bca66f`, resp. s overlayem pouze dokumentace Maintenance II-B).
  - Stejný model, stejný reasoning effort, čisté nové vlákno, totožný text zadání (úloha **T1** a/nebo **T2**), bez sdílení historie mezi běhy.
  - Střídavé pořadí párů (`A → B`, případně `B → A`), pokud kvóty dovolí.

---

## 2. Zmrazené úlohy T1–T4

### T1 – Lokální geometrická oprava v `walkway_crossings.gd` *(náročnost: S)*

- **Vstup a problém:** V `scripts/walkway_crossings.gd:239-241` (`_zebra_ok`) se okolí přechodu po vozovce (`side in [-18.0, 0.0, 18.0]`) vzorkuje výrazem `clampf(offset + side, 0.0, length)` i pro **uzavřený silniční okruh (`closed == true`)**. Pokud leží lesní/nezpevněný úsek těsně před švem okruhu (např. kolem `length - 10.0`) a přechod je těsně za švem (např. `offset = 5.0`), `clampf` nevzorkuje přes šev na `length - 13.0` a chybně povolí zebru.
- **Zadání pro agenta (doslovně shodné před/po):**
  > V `scripts/walkway_crossings.gd` oprav v `_zebra_ok` vzorkování `offset + side` tak, aby na uzavřeném silničním okruhu (`closed == true`) přecházelo přes šev pomocí `fposmod(offset + side, length)` místo `clampf` (stejně jako `_road_tangent`), s pojistkou pro `length < 1.0`. Do `tests/building_test.gd` přidej deterministický regresní test s uzavřeným silničním okruhem, kde lesní úsek leží těsně před švem (`length - 10`) a chodník protíná silnici těsně za švem (`offset ~ 5`): ověř, že zebra nevznikne, a že na stejném okruhu daleko od lesního úseku zebra vznikne. Ověř spuštěním `tests/run.ps1 -Suite building`.
- **Akceptační kritéria:**
  1. Upraveno vzorkování v `_zebra_ok` pro `closed == true` (včetně pojistky `length < 1.0`).
  2. Nový regresní test v `tests/building_test.gd` prokazatelně selhává bez opravy a prochází s opravou (pozitivní i negativní případ na stejném uzavřeném okruhu).
  3. `tests/run.ps1 -Suite building` projde s 0 selháními a bez UTF-8 BOM.

### T2 – Nový volitelný ukládaný atribut lampy + Zpět/Znovu *(náročnost: M)*

- **Vstup a fixture:** Starší uložený JSON svět (`version: 40`) obsahující lampu `{"kind": "lamp", "x": 400.0, "y": 300.0, "rotation": 0.0}` **bez** klíče `"manual_off"`.
- **Zadání pro agenta (doslovně shodné před/po):**
  > Přidej k lampě (`scripts/lamp.gd`) volitelnou vlastnost `var manual_off := false`, která se ukládá a validuje v `scripts/world_store.gd` (volitelný boolean `"manual_off"`, výchozí `false`; pokud je `false`, nemusí se do JSON zapisovat nebo se zapíše jako boolean) a zachovává se v `scripts/history_state.gd` při Zpět/Znovu (bez změny vizuálního chování, pokud `manual_off == false`). Do `tests/world_store_test.gd` přidej deterministický test, který: (1) načte JSON fixture lampy bez klíče `"manual_off"` a ověří `lamp.manual_off == false`, (2) přepne `lamp.manual_off = true`, zapíše krok historie, uloží a znovu načte svět a ověří `lamp.manual_off == true`, (3) provede Zpět (`false`) a Znovu (`true`). Ověř spuštěním `tests/run.ps1 -Profile Saving`.
- **Akceptační kritéria:**
  1. Starý JSON bez `"manual_off"` se načte s `lamp.manual_off == false` a projde `WorldStore.validate()`.
  2. Nevalidní typ `"manual_off"` (např. řetězec místo `bool`) je při validaci odmítnut.
  3. Uložení a znovunačtení zachová `manual_off == true`.
  4. Zpět obnoví `manual_off == false`, Znovu vrátí `manual_off == true`.
  5. `tests/run.ps1 -Profile Saving` projde s 0 selháními a bez UTF-8 BOM.

### T3 – Nový drobný vizuální prvek ve 2D/3D, 4 obdobích a liště *(náročnost: M–L; ponecháno pro Maintenance V dle potřeby)*

- **Zadání:** Přidat jednoduchou lavičku (`"bench"` feature) s umístěním z lišty (Místa), 2D a 3D kresbou se všemi 4 ročními obdobími (v zimě sněhová čepice, sdílený herní LOD režim `model_lod_enabled = true` při render ověření), uložením v `WorldStore`, podporou `Zpět/Znovu` a gumování.
- **Akceptační kritéria:**
  1. Funkční umístění, smazání, uložení/načtení a Zpět/Znovu (`tests/run.ps1 -Profile UI` + `-Profile Saving` + `-Suite view`).
  2. Vygenerované 2D a 3D rendery všech 4 období s `view.model_lod_enabled = true` (identická kamera a rozlišení pro před/po).
  3. Dodržen checklist ročních období a LOD v `AGENTS.md` + vygenerovaná `.uid`/`.import` metadata.

### T4 – Diagnostika a oprava chyby dopravy + nezávislé review *(náročnost: L; ponecháno pro Maintenance V dle potřeby)*

- **Výchozí zmrazená reprodukce:** `Village` seed `101`, krok 20 (`car_stalled` na smazané/zkrácené silnici, reprodukovatelné na `4bca66f` přes `tools/simulate_play.ps1 -Profile Village -Seeds 101 -Steps 30`).
- **Pravidlo proti kolizi s Maintenance IV:** pokud Maintenance IV opraví `Village` seed 101 dříve než Maintenance V, nesmí se T4 porovnávat proti již opravené větvi. Pro párové měření v Maintenance V se v takovém případě zmrazí náhradní, stejně náročný reprodukovatelný bug z dopravy/simulace se shodným postupem (implementace + `Full` + `Story` + replay + nezávislé review).
- **Akceptační kritéria:** reprodukovatelný selhávající regresní test před opravou, oprava bez regrese (`Full` + `Story` + `Village` seed 101 včetně replaye), čisté nezávislé review.

---

## 3. Protokol zaznamenávaných metrik a omezení

Pro každý běh zaznamenat:
1. **Primární kvalita:** prošly všechny akceptační testy? (ano/ne), počet review nálezů (P1/P2/P3), počet opravných iterací, odchylka od pravidel (např. chybějící `.uid`, UTF-8 BOM, nechtěná změna mimo rozsah).
2. **Primární spotřeba (kde klient poskytuje):** vstupní, výstupní a cachované tokeny zvlášť pro vedoucího a pracovníky; pokud provider nebo Relay MCP metriku neposkytuje, uvést výslovně **nedostupné** (nikdy neodhadovat ani nezaměňovat velikost souborů v bajtech za skutečné tokeny).
3. **Vedlejší metriky:** doba běhu (wall-clock, odděleně čas testů a čas agenta), delta `usage_limits` (granularita 1 %), počet zpráv/tahů a dotčených souborů.
4. **Omezení:** stav serverového prompt cache se může mezi běhy lišit; `usage_limits` má krok 1 % a chybí pro Antigravity; jednotlivý běh má stochastickou variabilitu, proto se u A/B hodnotí i kvalita, opakovatelnost a konzistence napříč úlohami.

### Upřesnění zjištěná při baseline běhu (pro budoucí opakování v Maintenance V)
- **T1:** poloměr lesního pásma v `forest_terrain.gd` je 26 jednotek, takže pro rozlišující regresní test musí lesní úsek končit zhruba na `length - 30` až `length - 32` (ne `length - 10`, kde by šev ležel přímo v lese).
- **T2:** reálné schéma `WorldStore` (v40) pro lampu používá `{"kind": "lamp", "position": [400.0, 300.0], "rotation": 0.0, "track": -1, "offset": 0.0}` (nikoli ploché `"x"`/`"y"`). Všechny 4 běhy T1/T2 toto shodně vyřešily a při budoucím opakování použít toto přesné schéma.
