# Mola a přistávání plachetnice

Ve **Stavbách → Molo** přilož molo k břehu. Světlý náhled potvrzuje místo, červený znamená, že chybí suchý vstup, dostatečná voda pro trup nebo volný příjezd. Na jezírko patří nejvýš dvě mola s odlišnou vlajkou. Molo lze přetáhnout Rukou nebo odstranit gumou. Postavičku lze na prkna položit rukou. Po smazání celého jezírka zůstane molo na souši a vyřadí se z plavby. Guma na molu samotném vrátí stojící postavičky na jeho suchý vstup.

V režimu kotvy loďka vybírá podle délky skutečné dosažitelné trasy. U příjezdu se postupně srovná, poslední přímý úsek projede nejvýš rychlostí 12 mapových jednotek za sekundu a zastaví vedle mola. Ve volné plavbě nejdřív vycouvá z úzkého stání a pak pokračuje obvyklým způsobem. V zimě plavba stojí a po oblevě se vyhodnotí voda znovu.

## Rozhraní pro přepravu

Souřadnice jsou v jednotkách mapy. 3D je promítá stejně jako existující loďku.

- `Main.piers_at(lake_index)` vrací postavená mola na jezeře. `Pier.lake_index()` vrací aktuální index, případně `-1`. Index jezera se po editaci může změnit, proto pro cíl jízdy drž odkaz na molo a před použitím ověř, že je stále ve světě.
- `Pier.access()` vrací `{index, approach, berth, heading}`, nebo prázdný slovník, pokud chybí průjezdná voda. `entry_point()`, `waiting_points()` a `transfer_point()` vracejí suchý vstup, dvě místa na prknech a bod přestupu u boku lodi.
- `Main.route_to_pier(position, pier)` a `Main.pier_route(source, destination)` vracejí `{points, length}`, nebo prázdný slovník. Délka počítá i vycouvání z obsazeného mola a přímý dojezd. Pro obousměrnou dostupnost ověř obě volání. Výsledky popisují geometrii i za mrazu.
- `Boat.request_dock(pier)` požádá o jediný konkrétní cíl a používá stejný příjezd jako čekací režim. Vrací `false` při neplatném cíli, na ledu, v ruce nebo u neautonomní loďky. `Boat.docked_pier()` vrací molo, u kterého loďka právě stojí ve správném směru a s nulovou rychlostí. Po editaci světa nebo obnovení přepočítá loďka trasu. Stav budoucí přepravy si má vlastní cíl po takové události ověřit a případně znovu vyžádat.

Společná bezpečná plocha už obsahuje rezervu na celý trup vůči mapě i 3D břehu. Pro otáčení a volnou plavbu se od ní odřízne půdorys mola zvětšený o poloměr trupu. Přímý pruh vedle prken používá užší obrys srovnaného trupu. V mapě i 3D jsou barevné vlaječky, dřevěná prkna a zimní sníh. Ve 3D se neprůhledné `BoatModels.pier(flag, winter)` slučuje s okolní statickou geometrií bez samostatného LOD. Pohyb lodi používá stávající LOD a nepřestavuje statický svět.

Ukládaný formát měl v této etapě číslo 34. Starší uložené světy se načítají bez potřeby dat o molech. U mola se uloží poloha, natočení, strana přistání a vlajka. Příslušnost k vodě a dostupnost se odvodí z aktuální geometrie. Přeprava cestujících formát rozšířila na 35; viz [boats-passengers-mvp.md](boats-passengers-mvp.md).

## Ověření

Cílená lodní sada prošla 203 kontrolami, `Full` 3377 kontrolami a skutečné PC vykreslení v OpenGL Compatibility 13 kontrolami. Všechny běhy byly bez chyb.

Cílená lodní sada pokrývá limit dvou mol, obě orientace šikmého břehu, příliš úzkou zátoku, přistání z obou stran, bezpečný pohyb, přesun, smazání, Zpět/Znovu, uložení, led i oblevu. Pro skutečné 2D a 3D rendery z herní scény použij `tests/view_test.gd` s `--boats-only --pier-renders=<existující dočasný adresář>` v OpenGL Compatibility. Vznikne 11 snímků, oba pohledy ve všech čtyřech obdobích a večer, plus detail u mola. Snímky jsou v `%TEMP%\vlacky-piers-gl\`.

Na Galaxy Tab A7 (SM-T500) běžel `tools/experiment-3d-android.ps1 -Device R9TR30LB53J -Profile gameplay_piers -Fixture regular -RenderingMethod gl_compatibility -KeepInstalled`. Tři 12sekundové běhy zachovaly stejný 3D pohled, rozlišení 1280 × 768 a skutečný čas. V každém ujely vlaky přibližně 1550 a auta přes 6110 mapových jednotek.

| Scéna | Průměr | P95 | Maximum | Draw calls |
| --- | ---: | ---: | ---: | ---: |
| Bez mol | 25,70 ms | 31,91 ms | 44,55 ms | 147,88 |
| Dvě mola a přistání | 26,83 ms | 33,19 ms | 42,31 ms | 149,83 |
| Bez mol znovu | 25,29 ms | 31,71 ms | 42,13 ms | 147,77 |

Loďka ujela 86 mapových jednotek a zastavila u mola. P95 při přistání je asi o 1,38 ms vyšší proti průměru obou referencí a pod cílem 40 ms. Vizuální kontrola proběhla na skutečném snímku `piers.png`. Snímek a protokoly jsou v `%TEMP%\vlacky-tablet-3d-63095af537704c4992b7e413749cbc10\`.

Umístění je u stísněného nebo ostře zalomeného břehu záměrně přísné. Měření na A7 pokrývá jednu běžnou scénu.
