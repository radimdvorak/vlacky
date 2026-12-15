# Plán rozvoje Vláčků

Jen otevřené úkoly a náměty. Hotové funkce jsou v [README](README.md), vydané změny v [CHANGELOG](CHANGELOG.md) a dřívější rozhodování v historii Gitu a dokumentech `work/`. Při práci respektovat [AGENTS.md](AGENTS.md).

## Nejbližší kroky

1. **Vyzkoušet s dítětem na tabletu:** novou spodní lištu (čtyři bloky, Voda, Místa, Doprava), hřiště, autobusovou točnu, zahradu, čerpací stanici a přepravu postavičky plachetnicí mezi moly, plavbu po potocích s tůňkami a mosty; ověřit objevitelnost dotyků a přirozenost reakcí; prohlédnout nové vzdálené lesy (HLOD) při zoomu a v kabině. Současně delším hraním zkontrolovat plynulost (krok provozu 1/20 s, mlha při 85 % rozlišení, přepínání LOD korun), zahřívání a chování při návratu ze 3D do 2D.
2. **Malebnost dál:** okraje kolejí jsou hotové (B-lite, hrubší štěrk, plynulé spoje lože i kolejnic; [work/railside-painted-pilot.md](work/railside-painted-pilot.md)); dál břehy vody a tunel (viz [níže](#malebnost--drobnosti-a-nepravidelnosti)). Louka, pole, krajnice silnic a kmeny stromů jsou hotové; rezerva na A7 je malá, proto každý přírůstek nejdřív změřit (`-Profile fieldroad_cost` a spol.).
3. **Výkon, otevřené body:** viz [Výkon a měření](#výkon-a-měření).
4. **Linuxový balíček:** experimentální linuxový balíček ověřit při běžném hraní na desktopovém Linuxu (např. Steam Deck) před případným zařazením do vydání.
5. **Skript na ověření draftu:** kontroly z [work/release-actions.md](work/release-actions.md#ověření-draftu) (soubory, podpis, součty, commit, certifikát a verze APK) spojit do jednoho příkazu pro vydávání přes agenta.
6. **Překlady textů hry:** zdrojem zůstává čeština; texty přesunout do překladových tabulek Godotu (`tr()`, CSV/PO), nejdřív angličtina. Rozhodnout, jak s texty kreslenými v `_draw()`, s názvy míst/postaviček a s delšími texty v nabídce pro rodiče; hlídat, aby se delší anglické popisky vešly do tlačítek bez čtení (děti nečtou, ale rodiče ano).
7. **Sentry na Linuxu:** `tools/sentry-sdk.ps1` připravuje nativní knihovny jen pro Windows a Android, proto linuxový build hlášení chyb vynechává. Doplnit linuxové knihovny se stejným ověřením SHA-256, zapnout DSN v `tools/linux.sh` (výchozí stav ve hře dál vypnutý), ověřit spuštění a testovací hlášení a upravit `PRIVACY.md`, pokud se tím něco mění.
8. **První stínový frame 3D:** jednorázová ~500 ms špička při první alokaci směrového stínového atlasu (existovala už před novými modely zvířátek). Benchmark ji zahřívá před měřením (`experiments/view3d/animal_prewarm.gd`); produkční zahřátí řešit samostatně s ohledem na stínové masky na A7/G73, opakované zapnutí stínu a měření na zařízeních. [Podrobnosti](work/character-art-iv.md#měření-první-stínové-atlasové-špičky-jen-benchmark)
9. **Další animace postaviček a zvířátek:** klidové animace a mávání (VI-D), kosterní animace, naklánění trupu a ruce u pevných částí ([zpráva VI](work/character-art-vi-integration.md)).
10. **Zamrznutí při prvním vstupu do 3D:** se studenou cache stojí A7 první vstup do 3D a první animované figurky 4–5 s, ve větším testovacím světě až 8,5 s. Připravit shadery během načítání (kandidát: vykreslit walk materiály obou skupin mimo obraz, odhad +4–5 s studeného načítání) a zopakovat měření ze [zprávy VI, část B](work/character-art-vi-integration.md#b-první-spuštění-shaderů-na-a7-ve-skutečné-hře).
11. **Konzistentní pauza:** pozastavení má zastavit celou herní simulaci, i už rozejité postavičky a zvířátka a další pohyby řízené tweeny (`scripts/cargo.gd`; prověřit `fuel_station.gd`, `rail_feature.gd`, `track.gd`, `train.gd`, `view3d/world_view.gd`). Tweeny rozhraní a hudby pauzovat nemají. Jde o sdílenou simulaci, tedy delegovat.
12. **Maintenance VIII (návrh etap):** audit a baseline jsou v [work/maintenance-viii.md](work/maintenance-viii.md) (A1 architektura, A2 AI kontext, A3 časy testů, A4 nástroje, A5 protokol T1/T2/T5); navržené pořadí VIII-B (AI kontext) → VIII-D (produktivita testů) → VIII-E (nástroje) → VIII-C (architektura) → VIII-F (ověření a benchmark agentů).

## Nápady s prioritou (po postavičkách)

- **Astronomical Sky (skutečná noční obloha a nebeské jevy ve 3D):** pětietapová koncepce ([work/astronomical-sky.md](work/astronomical-sky.md)). **Etapa I – Starfield + režim Noc** je vydaná ve `0.38.0`, **Etapa II – Moon & Sun** ve `0.39.0` (§11–§12), **Etapa III – Deep Sky** (Mléčná dráha, skutečné planety a sdílený model viditelnosti) ve `0.40.0` (§13), **Etapa IV – Planetarium** (souhvězdí s ilustracemi, pozorování oblohy, volitelný hlas, dalekohled; IV-A–IV-E) ve `0.41.0` ([§14](work/astronomical-sky.md#14-etapa-iv--planetarium-koncepce-a-plán-vedoucí-2026-12-14)). Zbývá:
  1. **Ověření na zařízeních:**
     - delší živé hraní s dítětem na tabletu: automatický den a období, pozorování oblohy a dalekohled;
     - fyzické dotykové ovládání včetně Android Zpět v pozorování a dalekohledu;
     - čitelnost srpku Měsíce na telefonu.
  2. **Hlas planetária:** uživatel si poslechne namluvené názvy (vzorky v `%TEMP%\vlacky-asky4-voice-samples\`, výroba přes `tools/astronomy/build_voice.py`). Podle toho jednotlivé nahrávky případně přegenerovat. Hlas zůstává volitelný a ve výchozím stavu vypnutý.
  3. **IV-F Observatory:** malá hvězdárna v Místech (2D i 3D, čtyři období, LOD, cíl postaviček, vstup do pozorování). Samostatná etapa; nejspíš vyžaduje nový typ stavby v uloženém světě.
  4. **Drobnosti dalekohledu a planetária:**
     - fáze Venuše a Merkuru ve `standard` fallbacku;
     - zákryt planet Měsícem;
     - výraznější prstence Saturnu ve `standard`;
     - některé ilustrace v zimním sněžení skoro mizí, protože sněžení silně tlumí hvězdy.
  5. **Moto G73, kabina:** P95 asi 37 ms nad limitem 33,3 ms. Stejně tomu bylo už v 0.40.0, optimalizovat samostatně. Planetárium a dalekohled limit na G73 splňují (měřeno na revizi před finalizací). Na finální revizi 0.41.0 se G73 neměřil, takže zbývá krátká kontrola včetně `eyepiece_bright` ve `standard`. Benchmarkový `-ReuseInstalled` dál neověřuje shodu nainstalovaného APK; to doplnit kontrolou hashe.
  6. **Etapa V – Sky Events:** padající hvězdy a meteorické roje se skutečnými radianty, konjunkce planet, zatmění Měsíce/Slunce a jemná volitelná upozornění.
- **Intenzita srážek:** možnost nastavit intenzitu deště / sněžení.

## Známé chyby

- **P3 — `Main._begin_feature` s nástrojem Stanice padá na indexu mimo rozsah** (`Toolbar.FEATURE_ACTIONS[_tool]` ve funkci `_begin_feature`, `scripts/main.gd`; existuje od 0.38.0). Běžným dotykem ani myší se nedá vyvolat: stanice jde přes `_begin_station_placement` a ostatní volající jsou hlídaní. Projeví se jen při přímém volání API v testu nebo nástroji (`_select_tool(Action.STATION)` + `_begin_feature(pos)`). Oprava: ochrana `FEATURE_ACTIONS.has(_tool)` přímo ve funkci a test.

- **Okrajové dotyky vstupní hvězdy Planetária a fyzické ověření (nález review C0, existovaly už před C0):** událost stisku s `canceled` může stisk hvězdy zarmovat a druhý prst na hvězdě převezme čekající stisk prvního (`scripts/view3d/sky_explorer.gd`, `_handle_entry`). Návrat z Planetária (tlačítko „Vrátit pohled dopředu“, dotyk dalšího prstu) není ověřen fyzickým dotykem na tabletu. Řešit s VIII-C (C1), podrobnosti v [work/maintenance-viii.md](work/maintenance-viii.md).

- **Testy po VIII-D (předáno do VIII-E):** ukončení potomků procesového stromu po zániku kořene runneru a bezpečné čtení `DiffHash` při zamčeném souboru (`tests/godot-import.ps1`, `tests/run.ps1`); `tools/test-manifest.ps1` porovnává skupiny jen přítomností labelu a sdílí klíče stejnojmenných fixtur; flaky wish-bubble v `view_models` (`tests/character_lod_checks.gd`); ověření limitů `Performance` v release buildu s path overrides.

## Známé chyby ze scénářů příběhů

Odhalil je `tests/story_simulation_test.gd` (profil `Story`) a noční simulace.

1. **P3 (návrh) — Zpět po krocích postaviček:** postavička, která sebere bednu (`scripts/produce_takers.gd:85–91`), zapíše krok do historie Zpět. Pokud hráč udělá tah a postavička ho pak následuje, Zpět vrátí bednu, ne hráčův tah. K rozhodnutí: jestli kroky postaviček do Zpět patří. Stejný jev brání v `aids_midwalk_infra_move` vrátit smazaný chodník přes Zpět po chůzi, proto tam dítě chodník položí znovu tahem.
2. **Detektor nočního živého hraní — nepokryté situace (jen evidence):** řetězové čekání za autem zastaveným dítětem (`tests/simulation/play_watch.gd`, `_held_set`) má pravidla pro železniční přejezd, stop čáru a vlastníka křižovatky ověřená jen ručně sestavenými testy v `play_traffic` (`_stopped_car_*`); v náhodných simulacích se tyto situace zatím neobjevily. Dvě vědomé meze jsou v [docs/dev/testing.md](docs/dev/testing.md): auto na křižovatce s jiným volným výjezdem přes `_free_exit` má do jeho nalezení čekání omluvené a auto na stop čáře před přejezdem zavřeným jen drženými auty se hlásí. Nález v těchto situacích nejdřív porovnej s těmito mezemi. Skutečné zablokování z uložených světů ≤ 0.28 hlídá detektor dál.

## Výkon a měření

Hotové a zdokumentované v `work/` ([cpu-cost](work/cpu-cost.md), [render-cost](work/render-cost.md), [gpu-cost](work/gpu-cost.md), [fog-cost](work/fog-cost.md), [lod-silhouette](work/lod-silhouette.md), [tree-trunk-study](work/tree-trunk-study.md), [painted-meadow-organic](work/painted-meadow-organic.md), [painted-fields-roadsides](work/painted-fields-roadsides.md)). Otevřené:

- **3D `stress` na A7 nad 40 ms (samostatný výkonnostní problém):** po Maintenance VI (VI-E, 2026-12-10) je P95 na Galaxy Tab A7 v `stress` `near` 42,1 ms a `cab` 44,2 ms (ustáleně 40,9 / 41,7), mapa 33,6 ms. Jde o celkovou zátěž snímku (simulace, `view.sync`), ne o záseky ani zbytečné kreslení; řeší se navazujícími úkoly v [Výkon po Maintenance VI](#výkon-po-maintenance-vi-samostatné-úkoly). Data: [work/benchmarks/maintenance-vi-e-final-a7-2026-12-10.json](work/benchmarks/maintenance-vi-e-final-a7-2026-12-10.json).
- **Frame guard v nadhledu A7:** kroky 1 a 2 dávají stejných 70 % původního rozlišení, takže návrat na 80 % trvá o klidné okno déle (čekání se může i zdvojnásobit). Upravit jen, bude-li to na tabletu vidět ([zpráva VI](work/character-art-vi-integration.md)).
- **CPU `stress` na A7:** ≈ 5 ms aktualizace mimo sondy nemá prokázanou příčinu (hypotézy v `work/cpu-cost.md`); měřit přímo na A7, teprve potom zvažovat změnu datového modelu (přenos jen změněných vozidel do 3D).
- **Provoz po odbočení vlevo na A7:** přednost protijedoucím (`acbe51c` proti `577c50d`, 2026-12-01) přidala ve 3D `stress`/`gameplay` ≈ 1 ms CPU aktualizace (+3,5 %) a 1–2 ms P95 ve scénách s provozem; parkoviště přešlo hranici 40 ms (P95 39,8 → 41,8). Ve 2D jen +0,08 ms výpočtu provozu. Nejdřív na A7 sondou `cpu_probe` rozdělit čas mezi výpočet přednosti (`road_traffic.gd`) a přepínání světel aut ve 3D, potom cíleně ušetřit (např. posuzovat jen auta blízko čáry, světla měnit jen při změně stavu) a přeměřit proti `577c50d`. Malá priorita, okem nepoznatelné.
- **GPU:** `regular` v nadhledu je omezen pixely; přímé měření GPU na A7 není (ani RenderDoc či AGI nezkoušeny). Jediná prokázaná páka bez změny vzhledu je rozlišení. Overdraw louky snížit jen výtvarně (zapracovat záplavy do podkladu, vyžaduje porovnání obrazu).
- **Mlha:** engine ji počítá celou za ~8 ms; zatím 85 % rozlišení. Příčina ceny není ověřena.
- **LOD korun:** po sjednocení šířky (0,5) může zbýt poskočení struktury povrchu; případně jemná vertex struktura v LOD1 a LOD2.
- **Velký 3D svět na Moto G73 (cíl P95 ≤ 33,3 ms):** měřeno 2026-11-26; omezení je **GPU (fill rate vzdálených hájků), ne CPU** (update ≈ 6–9 ms, provoz jen 2 auta; záznamník `hitch_world` potvrdil: i nejhorší snímky mají render 32–40 ms a žádný snímek nad 100 ms). Mapa je omezená stropem 30 FPS (mean ≈ 33,3 ms), její P95 je jen jitter. HLOD v2 je na telefonu ověřený jako přínos (−3,4…−5 ms, přepnutí bez špiček), v1 byl odstraněn v Maintenance IV-D. Nadhled/zblízka zůstávají ≈ 37–41 ms mean / 51–56 ms P95. Ředění vzdálených lesů je změřené (`grove_diag`): ≈ 1,3 ms na 10 %, výchozích 70 % je v nadhledu už u stropu 30 FPS; hlavní rezerva chybí **zblízka** (≈ 53 ms), kde lesy skoro nerozhodují. Cena zblízka byla hlavně sluneční stín; od 2026-11-28 má telefon v nadhledu malované masky (zblízka 33,3 / 39,9 ms při 2000×900, dřív 42,5 / 53,4 ms při 1400×630), kabina se sluncem 34,1 / 44,5 ms. Zbývá ověřit P95 kabiny při skutečném hraní. [work/3d-phone-large-world.md](work/3d-phone-large-world.md).
- **HLOD v2 s dítětem na tabletu:** vyzkoušet zoom kolem 55 jednotek, pohyb kamery, čtyři období a večer v běžném hraní; posoudit, zda změna tvaru vzdálených korun nevadí u obrazu, který dítě zná.
- **Přestavba 3D po úpravě na A7:** po cache `configure`, lamp a stínových masek trvá úprava jedné buňky velkého světa ≈ 1,0–1,3 s (dřív 3,1–3,7 s), studená stavba ≈ 2,9–3,0 s. Masky se od 2026-11-28 kreslí 4× rychleji, při prvním otevření 3D a přepnutí večera na pracovních vláknech po zobrazení a večerní sada až při přepnutí (na Moto G73: masky doplněny za 1,2 s, večer za 2,2–2,5 s, úprava +40–100 ms). Na A7 znovu změřit `painted_prepare` a úpravu; `ground_shadows` při úpravě bylo 0,4–0,6 s.
- **Příprava 3D světa:** studený vstup ≈ 0,7 s a první snímek ≈ 1 s, drahé fáze `scenery_terrain` a `scenery_meadow`; zlepšovat jen se změřeným důvodem (profil `prepare`).
- **Ověření po údržbě na zařízeních (odložené, před vydáním 0.32.0 nebylo blokerem; nové postavičky jsou změřené na A7 i Moto G73 v [work/character-art-iii.md](work/character-art-iii.md)):**
  - **Galaxy Tab A7 (`4f20c08` vs `4bca66f` A/B bez zjistitelné regrese, cíl P95 ≤ 40 ms, [3d-gameplay-tab-a7-2026-12-07.json](work/benchmarks/3d-gameplay-tab-a7-2026-12-07.json)):** 1 běh na konfiguraci (menší rozdíly jsou v šumu, nikoli prokázané zrychlení/zpomalení); `regular` 7/7 ≤ 40 ms (`22,2–34,6 ms`, Δ −0,85 až +0,10 ms, guard 0), `gameplay_forest` (HLOD v2) 6/6 ≤ 40 ms (`18,5–25,4 ms`, guard 0); `stress` překračuje 40 ms v 6/7 případů na obou revizích (existující CPU limit 29–30 ms update již před údržbou, ne nová regrese).
  - **Moto G73 (cíl P95 ≤ 33,3 ms):** změřené 3 herní běhy na `7fa4150` ([3d-gameplay-moto-g73-2026-12-07.json](work/benchmarks/3d-gameplay-moto-g73-2026-12-07.json): `regular` 6/7 ≤ 33,3 ms, `cab` 33,9 ms / první úsek 42,0 ms; `stress` 5/7 ≤ 33,3 ms, `cab` 35,8 ms / první úsek 50,5 ms, `driver` 33,5 ms, `driver_fog` úsek 39,9 ms; `gameplay_forest` 6/6 ≤ 33,3 ms). Zbývá párové A/B na Moto G73 proti `4bca66f` a zbývající položky matice z [work/maintenance-iv.md](work/maintenance-iv.md) (samostatná ověřovací aktivita před vydáním).
- **Aliasing polí v dálce:** drobné brázdy a řádky plodin pod jedním pixelem se při pohybu kamery jemně vlní. Hloubková část je opravená; případný vzdálenostní LOD pro plodiny a brázdy chce vlastní A/B a schválení vzhledu, ne spekulativní zásah ([work/3d-surface-flicker.md](work/3d-surface-flicker.md)).

**Příkazy pro měření na A7** (sériové číslo z `adb devices`; benchmark ponechat nainstalovaný kvůli Family Linku):

```powershell
adb devices
$device = "SERIOVE_CISLO_Z_ADB_DEVICES"
.\tools\experiment-3d-android.ps1 -Device $device -KeepInstalled -Fixture regular -Profile gameplay
.\tools\experiment-3d-android.ps1 -Device $device -KeepInstalled -Fixture stress -Profile gameplay
# A/B s herním vykreslováním: -Profile lod_cost | trunk_cost | meadow_cost | fieldroad_cost | fog_cost | gpu_cost | render_cost
```

Benchmark nesmí instalovat/přepsat běžnou hru, její uživatelské kolejiště ani vypínat oznámení Family Linku. Neoznačovat profil s pevným krokem simulace za reálné FPS. Profily `tablet` (`gpu_cost`, `render_cost`) vypínají LOD modelů, herní vykreslování mají `gameplay` a profily `*_cost` kromě těchto dvou. Pro čistě dokumentační úpravu nejsou potřeba herní testy.

### Výkon po Maintenance VI (samostatné úkoly)

Maintenance VI (oddělení 2D a 3D vykreslování) je **dokončená** ([work/maintenance-vi.md](work/maintenance-vi.md#15-závěrečné-shrnutí)). Jediná produkční změna je VI-B1; na A7 zrychlila 3D světy s hřišti (S2 `near` P95 82 → 49 ms) a loďkami (S3 57 → 43 ms), obyčejný `stress` jen málo. Navazující úkoly, každý samostatně a se schválením (nezačaté):

- **`traffic.advance`:** největší položka simulace v 3D `stress` na A7 (P95 `near` 42, `cab` 44 ms při limitu 40); nejdřív změřit na A7, pak cíleně ušetřit.
- **`view.sync`, zbývající náklady:** přenos už přeskočí nezměněné transformace. Po zlevnění výšky vozidel jsou otevřené náklady na čtení DTO nákladu a detailní rozpad aktivních animací. Viz [Maintenance VII-D](work/maintenance-vii-d.md).
- **Hystereze podkroků dopravy:** po jednom snímku > 50 ms přejde doprava na 2 podkroky a vznikne řetěz pomalých snímků (E5); malá změna simulace, zisk hlavně v úvodním transientu.
- **Kresba aktivních hřišť ve 2D** (níže).

**Kresba aktivních hřišť ve 2D:** aktivní hřiště se ve 2D překreslují každý snímek (`Playground._draw` ≈ 1 ms/f na PC a ≈ 4,5 ms/f na A7 na hřiště); se šesti hřišti má A7 2D mapa P50 68 ms proti 28 ms ve `stress`. B1A to neřeší (jen 3D). Samostatný budoucí úkol (zatím neimplementovat; nejdřív změřit ve 2D na A7 se scénářem S2, nezhoršit vzhled ani časování houpačky/kolotoče). Možné směry:
  - oddělit statickou a dynamickou kresbu hřiště (podklad, konstrukce, sníh vs. houpačka, kolotoč, děti);
  - cache pevné geometrie (předpočítané trojúhelníky/`BatchCanvas` jako u O2 pro postavičky);
  - aktualizovat jen pohyblivé části (samostatné uzly nebo kreslicí vrstvy pro houpačku a kolotoč, překreslení jen při změně úhlu);
  - znovu využít připravené kreslicí příkazy (zaznamenaný `CanvasItem` s transformací místo nového tesselovaného batchu každý snímek).

## Malebnost — drobnosti a nepravidelnosti

**První výtvarný pilot, až bude stanovena cena vykreslování:**

Okraje kolejí jsou hotové; zůstávají:

1. **Břehy:** malé kameny, rákosí, orobinec, občas leknín; navázat na již existující písečný břeh. Neplést s plánovaným jemným pohybem kreslených tahů na vodě.
2. **Stavby a stanice:** střídmé varianty truhlíků, okenic, laviček, komínků a popínavé zeleně, bez zakrývání dveří či cestujících.
3. **Pole a roční období:** několik balíků slámy, nerovnoměrné řádky, jarní okvětní lístky, podzimní listí a zimní stopy.
4. **Později:** jemný vánek v blízké trávě, rákosí a vlaječkách; otestovat jako samostatnou levnou animaci.

Stejný seed a poloha dekorací v 2D i 3D; sdílené atlasy v 2D, neprůhledné sdílené meshe/`MultiMesh` a vzdálenostní skrývání ve 3D, změny pouze dotčených chunků. Respektovat sezóny a LOD podle `AGENTS.md`. Nejprve vizuální srovnání všech období a obou pohledů, potom A/B výkon `regular`/`stress`. Žádné nově přidané detaily neponechat, pokud se zhorší čitelnost nebo výkon.

## Otevřené ověření na zařízeních

- **Hraní s dítětem:** hřiště a kolotoč (včetně dotyků při oddálení), autobusová točna a dva autobusy, cesta postavičky mezi hřištěm/zahradou/domkem, zahrada a sklizeň, čerpací stanice a její interakce. Sledovat srozumitelnost bez čtení a to, zda automatika neruší volné hraní.
- **Doprava a stavění:** předjíždění a zpomalování aut v zatáčkách; T/X napojení a ostré silnice, lesní cesty a houpání; stavění pod vozidly, přenášení soupravy s nákladem, náhledy, koš a Zpět/Znovu. U hustých světů prověřit odezvu na delší tahy a výjimečné dlouhé snímky.
- **3D na Moto G73 a Galaxy Tab A7:** přejezdy přes mosty, tunely, kabina a kamera zpoza vozidla, rozhlížení a výběr vozidel, LOD při zoomu, zimní a večerní světlo. Dlouhý běh se skutečným provozem, zahřívání a baterie. Zvlášť kabina v mlze a návrat ostrosti po zásahu pojistky; po vydání 0.20.2 ověřit, že pravidelné záseky při pohledu na krajinu zmizely. [herní měření](work/3d-gameplay-tablet.md), [mlha](work/3d-fog-guard.md), [masky](work/3d-painted-tablet.md).
- **Plavba po potocích:** na A7 změřena (scéna `gameplay_boat_streams`, P95 ≤ 37 ms). Zbývá Moto G73, čitelnost přesýpacích hodin na displeji tabletu a delší hraní s několika loďkami a tůňkami.
- **Voda při zoomu na Moto G73:** na A7 je oprava ověřená včetně vzdálených ploch (skutečné jezero za ohniskem 252,9 jednotek, synteticky 333,3; [work/3d-surface-flicker.md](work/3d-surface-flicker.md)). Na telefonu zbývá stejný profil, hlavně PowerVR a přepnutí rozlišení 1,25 ↔ 1,5.
- **Obsah a stabilita:** na A7 dověřit skály, hřiště, lampy a zahradu v 2D/3D a při přestavbách; u lamp pokládání řad a světlo na fasádách/mostech. Projít nové přechody se zebrou, dřevěné pěší přechody, lávky a adaptivní výšky 3D mostů s dítětem (včetně měření výkonu na A7): čekání postavičky na vlak, brzdění auta, podjezdy pod mosty a zasněžené varianty. Uložení během chůze či hraní, přechod do pozadí, pauza, hudba, volitelná Sentry diagnostika. [Zprávy o pádech](work/crash-reporting.md).
- **Kompatibilita:** aktualizace APK a MSI se zachováním uloženého světa, přepínání vzhledu ovládání, jiná GPU a velikosti okna. Případné srovnání Mobile/Vulkan na A7 výhradně jako izolovaný benchmark, nikoli změnu rendereru hry.

## Křižovatky a značky

Postupně, každý krok vyzkoušet před dalším:

1. **Vyzkoušet značky na tabletu:** objevitelnost ťuknutí na křižovatku a cyklování hlavní silnice, čitelnost značek při běžném zoomu a ve 3D (žlutá plocha hlavní silnice je ve 3D tmavší), délka pojistky 8 s při husté hlavní. Čitelnost blinkru a brzdových světel čekajících aut (2D i 3D) a délka čekání odbočujících vlevo v proudu protijedoucích (asi 1,5 s).
2. Později zvážit souběžný průjezd nekřížících se drah křižovatkou, pokud samotná úprava přednosti nebude stačit; také semafory a jejich řízení.

## Nákladní auta a bedny

1. **Nákladní auto s ložnou plochou** (nabídka Silnice): 2–3 bedny, dítě je rukou nakládá a vykládá ve stojícím autě. Delší a pomalejší, nepředjíždí, nejezdí na parkoviště; počítá se do limitu 32 vozidel. Rozestupy a zatáčky podle délky, výběr v kabině 3D, bedny viditelné na korbě, roční období a LOD.
2. **Rampa / sklad u silnice** s hromádkou beden, kde nákladní auto zastaví jako autobus.
3. **Překladiště vlak ↔ sklad ↔ nákladní auto** s pomocníčky jako u stanic.
4. **Přání s bedýnkou** u domků, zahrady a hřiště jako pozvánka, ne úkol.

## Sezónní témata

Volitelná sváteční vrstva navázaná na roční období a kalendář, bez změny herních pravidel a bez zatížení čitelnosti kolejí či výkonu na tabletu (sdílené modely a vrstvy ve 2D i 3D, ověřit v obou pohledech a při Večeru).

1. **Vyzkoušet Advent / Vánoce s dítětem:** připlutí tlačítka hvězdičky, vánoční dekorace, sněhuláka, čepičky a stylizovaný kouř na tabletu (výkon na Galaxy Tab A7 je změřený v limitu P95 ≤ 40 ms: [work/christmas-a7-perf.md](work/christmas-a7-perf.md), [work/chimney-smoke-experiment.md](work/chimney-smoke-experiment.md)).
2. **Věneček na čele lokomotivy (po vyzkoušení na tabletu).**
3. **Další období roku (později):**
   - **Jaro / Velikonoce:** barevná vajíčka u keřů a v zahradě (reakce na dotyk), rozkvetlé stromy, pampelišky, mašlička/košíček u králíčka.
   - **Léto / prázdniny:** slunečníky a deky u břehů jezer a mol, vlaječkové girlandy u stanic/hřiště, jahody/třešně v zahradě, večerní světlušky u lesa a vody.
   - **Podzim / sklizeň a lampiony:** dýně u domků a v zahradě (večer jemně svítící lucernička), papíroví draci, balíky slámy na polích, hromádky listí s reakcí na dotyk.

## Další připravené práce

- **3D příprava a spolehlivost:** zkrátit pouze prokázané drahé fáze, ověřit dělení práce při přestavbě a první GPU snímek na tabletu. Dohlédnout na stínové masky při změně domků, terénu, sezóny a počasí; projekci masek na zvýšené objekty řešit jen při skutečné vizuální potřebě. [Příprava](work/3d-preparation.md), [stínové masky](work/3d-painted-tablet.md).
- **3D modely:** A/B ověřit malované detaily v neprůhledném atlasu místo zbytečné geometrie a jemné vertex colors u vozidel či tunelů. Rozšiřovat LOD na lokomotivy, autobusy a zvířátka po samostatném ověření měřítka, kabiny, nástupu a nákladu; [modely](work/3d-models-all-platforms.md), [postavičky](work/3d-character-lod.md), [malovaný člověk](work/character-art-ii.md). Prověřit čitelnost hran a blikání detailů v pohybu; u tunelů zvlášť překřížení pláště v ostré zatáčce ([diagnostika](work/3d-tunnel-surface.md)).
- **Krajina a vzhled:** pomalé kreslené tahy na vodě, případně dvě jemné vrstvy vzdálených kopců; vždy nejprve vizuální experiment s výkonovým měřením. 3D zalévání zahrady doplnit o konev, kapky a tmavší mokrou půdu jako ve 2D; zahradu dále rozšířit o květiny či altán až podle hraní dítěte. [Zahrada](work/garden.md).
- **Lampy a čerpací stanice:** zvážit lampy podél navazujících úseků a na mostech, omezení drahých přípravných operací, samostatné vypnutí lampy. Ve 3D čerpací stanici doplnit hadici, reakci stojanu a večerní světlo, jen pokud současná kvalita a výkon dovolí; [lampy](work/lamps-hybrid.md).
- **Záseky mimo 3D:** ověřit dlouhé stavební sekvence a náhledy silnic; případnou drahou přípravu velkého 2D světa rozdělit do snímků. U zahrady prošetřit půlsekundové 2D snímky, byly však zaznamenány i bez ní. [Výkon 2D](work/performance-report.md).
- **Zvuky přírody:** samostatný posuvník `Ambient` zatím není a v panelu Zvuk se neukazuje. Sběrnice `Ambient` je připravená; posuvník přidat až s prvním ambientním zvukem.
- **Android diagnostika:** ověřit zprávu Sentry, offline frontu, nativní pád a symboly; podle potřeby přidat klasifikaci ukončení kvůli paměti pomocí `ApplicationExitInfo`. Nezaměňovat nepřítomnost crash reportu za důkaz OOM. [Postup](work/crash-reporting.md).
- **Pozvánky k hraní:** jemné propojené reakce okolí (zahradník mávne projíždějícímu vlaku, králíček reaguje na bedýnku, dítě na skluzavce zamává); případně houpnutí vagonu také ve 3D. Nesmí spouštět další úkoly ani více souběžných rušivých animací. Později střídavá výhybka s předností ručního ťuknutí a pozorovací režim „Nech to běžet“. Ověřit, že automatizace nepřebírá hru dítěti.

## Stavební pomůcky

První etapa i Etapy E, F a G (Mřížka 90°/45° pro silnice/cesty/chodníky, Magnet a Mřížka pro domy, zahrady, hřiště a lampy, přenos přístupových chodníčků při přesunu, automatické chodníky podél nových i stávajících silnic s lávkami přes potoky, vkládání přechodů pro chodce ťuknutím na silnici v nástroji Chodník a profil simulací `Village`) jsou v `main` ([work/building-aids.md](work/building-aids.md)).

- **Building Aids II ([koncepce](work/building-aids-2.md)):** zbývá v samostatné větvi:
  1. **Etapa H:** Mřížka pro koleje (rovné úseky, souběžné tratě a plynulé oblouky s respektem k poloměrům a napojení).
- **Ověření na zařízeních:** vyzkoušet Mřížku (90° i 45°), Magnet, automatické chodníky, ťuknutí přechodu na silnici (včetně citlivosti prahu při oddálení), přichytávání zahrad/hřišť a řady lamp s dítětem na malém telefonu a tabletu (objevitelnost tlačítek, napojování v zatáčkách, čitelnost značek).
- **Další měření 2D stavění:** na A7 jsou cache kresby silnic, předfiltr překážek, lehká invalidace `Landscape`, chodníky, řady lamp, dlouhý tah silnice i automatické chodníky změřené ([výsledky](work/building-aids.md#doplňující-měření-2d-stavění-na-a7-chodník-dlouhý-tah-lampy)). Zbývá změřit stejnou 2D zátěž na Moto G73 ([Benchmark](tools/road_preview_diagnostics/README.md)) a dopad 45° mřížky (`road_grid45`, `open_road_grid45`) i dalších pomůcek z Building Aids II na A7 a Moto G73.
- **Později:** venkovská silnice, vesnická/městská ulice a alej; pozemky, ploty, předzahrádky, návsi a náměstí.

## Nápady bez pořadí

- **Cestující v loďce:** váhy a výběr cíle podle délky plavby.
- **Otočení loďky v tůňce.** Prověřit možnost bezpečně obrátit směr uprostřed potoka, když má loďka v tůňce dost místa na otočku.

- Samostatná garáž pro auta s otevíracími vraty (jiná než lokomotivní depo).
- Autobusové nádraží s několika stáními a přenášením cestujících.
- Zúžená autobusová točna ve tvaru kapky ([studie](work/bus-turnaround-concepts.html)).
- Více postav (např. medvěd), lavičky a další malé reakce zvířat či cestujících.
- Ruční závory a návěstidla; páčka výhybky a volba směru auta na křižovatce.
- Úprava břehů jezer štětcem a přesouvání vodních toků.
- **Lodě na jezírku — další etapy.** Parník s pomalými oběžnými koly, bafáním, krátkým zahoukáním a osvětlenou kabinou v noci. Drobnost: změření integrované loďky s cestujícím na Moto G73.
- Volitelné automatické přidání vlaku a stanice, jemné přichycení zoomu kolem 100 %.
- **Známé omezení přednosti na křižovatkách:** když dvě auta bez vzájemné přednosti dorazí ve stejném kroku simulace, kdo pojede první, může o jeden takt záviset na pořadí zpracování aut (živé členství v příjezdovém pruhu, stav nastavený během kroku, přidělení volné rezervace). Kolizi ani zablokování to nezpůsobí (výhradní rezervace a kontrola volného prostoru). Úplné řešení = dvoufázové vyhodnocení se zdvojeným stavem aut v `road_traffic.gd` (`_advance`, `_junction_state`); dělat jen při viditelném problému.

## Odložené

- Kopce a skutečný výškový terén (svahy, rampy); původní návrh v commitu `a6dc78d` a [studie](work/landscape-concept.html).
- Jiná hračka: vesmírná výprava (raketa, planety, namluvené zajímavosti).
