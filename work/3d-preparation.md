# Příprava 3D krajiny — současný stav

2026-11-10, Galaxy Tab A7 SM-T500 / Adreno 610, Godot 4.7.2 release, Compatibility. [Data](benchmarks/3d-preparation-2026-11-10.json). Měří `tools/experiment-3d-android.ps1 -KeepInstalled -Profile prepare`: první stavba nového světa, čtyři opakované stavby téhož světa a druhý nový svět, vždy s rozpisem fází `WorldView.build_phases` a třemi následujícími snímky.

## Výsledek

| Zátěžový svět | Před | Po |
| --- | ---: | ---: |
| První stavba | 1 021 ms | 401 ms |
| Opakovaná stavba (po úpravě kolejiště) | 512–550 ms | 302–306 ms |
| První 3D snímek po stavbě | ~100 ms | ~100 ms |

Běžný větší svět má po úpravě první stavbu 400 ms a opakovanou 306–309 ms. První vstup do 3D ve hře tak trvá přibližně 0,5 s (stavba a první snímek); opakovaný vstup beze změny zůstává okamžitý. Obraz je na PC snímcích shodný.

## Co měření ukázalo

- Snímek ~1 s po vzniku nového světa patří první 2D kresbě celé mapy, ne 3D: ve druhém světě ve stejném běhu trvá stejně a samotný 3D snímek po něm jen ~100 ms. Ve hře je mapa nakreslená dávno před vstupem do 3D.
- Vozidla: každé se skládalo z dočasných krychlí a válců a slučovalo vrchol po vrcholu (488 ms při první stavbě). Teď se pro každý druh postaví šablona ve dvou zkušebních barvách; vrcholy barvy vozidla a jejího tmavšího lemu se jen přebarví. Barvy vrcholů mají 8 bitů a ořezávají se, proto porovnání s tolerancí jednoho kroku. Zátěž: 488 → 88 ms.
- Výšky pro vozidla se po každé stavbě znovu vzorkovaly po 2 jednotkách; profily teď přebírají výšky, které stavba už spočítala pro koleje a silnice.
- Pražce se počítají z navzorkované tratě místo plného výpočtu polohy vozidla (90 → pod 1 ms na PC).
- Velké jednobarevné povrchy (lože, kolejnice, silnice, náspy, voda, tunely) se skládají do jednoho meshe celými poli místo opětovného slučování vrchol po vrcholu.
- Terén: pevné rodiny instancí a barvy mimo smyčky; buňky daleko od cest, staveb a jezer přeskočí test volného místa.
- Závory sdílejí jeden mesh sloupku a ramene.

## Zbývá

Největší zbývající fáze (zátěž, opakovaná stavba): terén 74 ms, náspy 35 ms, výšky tratí 26–30 ms, silnice a stanice 21 ms, značení 19 ms, pásy kolejí 17 ms, domky 17 ms. Další krok podle odezvy: rozložit stavbu do několika snímků s ukazatelem, případně stavět náspy a značení přímo do polí.

## Příprava po částech (2026-11-12)

- **Proč:** celá stavba statického světa (~235–325 ms na Moto G73, 300–400 ms na Galaxy Tab A7) běžela v jednom snímku pod hláškou „Připravuji 3D krajinu…“, takže hra na tu dobu zamrzla.
- **Řešení:** `View.rebuild`, `Scenery.build` a `Infrastructure.build` jsou korutiny. `View._phase` a `View.yield_if_due` po každé fázi a ve smyčkách terénu, louky, domků a vytváření dávek počkají na další snímek, jakmile úsek práce přesáhne `slice_usec` (14 ms). Děje se to jen při `incremental_build` (nastaví `ViewMode._prepare`); každý jiný volající (testy, benchmarky, `ensure_built` ze `set_mode`) dál dostane celou stavbu synchronně. `build_running` blokuje `sync()` a vnořenou přestavbu, dokud svět není hotový.
- **Moto G73** (profil `prepare`, `regular` / `stress`): souvislá přestavba 233–252 ms v jednom snímku; po částech 13–14 snímků, nejdelší úsek práce **29–31 ms**, nejdelší snímek **36–41 ms**, celkem 291–338 ms (práce 280–310 ms: režie čekání ~50 ms). První verze jen po fázích (bez smyček): úsek 55–60 ms, snímek 62–68 ms.
- **První 3D snímek po vůbec první stavbě** (kompilace shaderů a nahrání meshí, ~535 ms) tímto zůstává; hláška ho kryje (`_prepare` čeká tři snímky).
- **Test:** `experiments/view3d/smoke_test.gd`: dělená stavba (s `slice_usec = 1`) trvá víc než 8 snímků a dá stejný počet uzlů, stromů, domků, drobností louky a fází jako souvislá. PC experiment 130 kontrol, `view` 113 kontrol.
- **Neověřeno:** tablet (pomalejší, stavba ~0,3–0,4 s), skutečná hra s vlastním kolejištěm.

## Obnovování jen změněných oblastí (2026-11-12)

- **Řešení:** `scripts/view3d/scenery.gd` si pamatuje výsledek (instance a počítadla) každého chunku terénu (16 × 16 buněk) a každého bloku louky (8 × 8 buněk po 256 jednotkách) pod klíčem `_region_key`: roční období, příznaky `fake_shadows` a `distance_details`, buňky krajiny dané oblasti (chunk s obvodem o buňku, blok), všechny překážky v dosahu (úseky kolejí, silnic a potoků v kbelících po 128 jednotkách, plochy stanic a domků, jezera) a u okrajových bloků louky i obdélník země. Při přestavbě se oblast se stejným klíčem jen zkopíruje, ostatní se vygenerují. Paměť ukládá instance (pózy a barvy) a nepoužité klíče po přestavbě zahazuje. Domky, koleje, silnice, náspy, vytváření dávek a sloučení se dál staví celé.
- **Moto G73, `regular`** (profil `prepare`; `stress` stejně): čistá přestavba bez paměti 239 ms; beze změny světa (20 oblastí, všechny ze paměti) **155–159 ms** (−33 %); po úpravě jedné buňky (18 z 20 oblastí ze paměti, 2 přepočítané) **171–177 ms** (−27 %); po částech (bez změny) práce 183–216 ms, nejdelší úsek 22–36 ms, nejdelší snímek 34–44 ms.
- **Správnost:** `experiments/view3d/smoke_test.gd` (133 kontrol): první stavba přepočítá všechny oblasti; beze změny se použijí všechny a svět je shodný (počty a součty pozic instancí po dávkách, počítadla); přestavba po úpravě buňky dá totéž co čistá přestavba.
- **Co zbývá:** ~155 ms globálních fází (koleje a pásy, silnice, náspy, domky, vytváření dávek, sloučení); jejich rozdělení po oblastech by bylo další, větší krok (sdílené povrchy se slučují do jednoho meshe). Tablet a velké vlastní kolejiště neověřeny; paměť držená v mezipaměti roste s počtem instancí (řádově desítky tisíc instancí = jednotky MB).
