# Návrh 3D pohledů na stejné kolejiště

Zachovat současné 2D stavění a přidat prostorovou prohlídku i jízdu z pohledu vozidla. Jeden svět a jedna simulace: přepnutí kamery nemění jízdu, výhybky, dopravu, náklad ani uložení. První izolovaný experiment je připraven pro PC i tablet na větvi `experiment/3d-pc`: [spuštění](../experiments/view3d/README.md), [současné ověření](3d-pc-experiment.md). PC experiment již obsahuje krajinu, domky, přepravované předměty a cestující, řidiče auta i autobusu, mosty s nájezdy a průjezdné tunely. Běžný větší svět i zátěžová varianta jsou změřené na [tabletu](3d-tablet-experiment.md); výkon společné simulace zatím nesplňuje cíl pro integraci. Další dokončení zůstává k následné domluvě.

**Pohledy a ovládání:**

- **2D shora:** hlavní hraní, stavění a přenášení předmětů jako dosud.
- **3D nadhled:** prohlídka miniaturního kolejiště, zpočátku s pevným sklonem kamery, posunem a zoomem; později může navázat Kino.
- **Strojvedoucí:** kamera v lokomotivě. Drží směr jejího čela i při couvání, bez náhlého otočení; zatáčky sleduje plynule, poloha kamery zůstává ve vozidle.
- **Řidič:** stejná 3D scéna, jiná výška a umístění kamery v autě či autobusu. Zastavení, křižovatky a přejezdy přebírá ze simulace.

Pohled přepínat jedním tlačítkem kamery v horní liště vedle Ke kolejišti. Nabídnout 2D mapu, 3D nadhled a kabinu vybraného vozidla; kabina potřebuje zvolené vozidlo. Ve 3D ponechat zřetelný návrat do 2D, pauzu a zvuk; stavební gesta se nesmějí přenášet do zakrytého 2D světa. Návrat obnoví původní polohu a zoom 2D kamery. Po odstranění sledovaného vozidla přejít bezpečně do nadhledu. V první etapě se ve 3D nestaví ani nepřenášejí předměty.

**Zobrazení a technický základ:**

- Pracovní výtvarný směr: barevná hračková miniatura, jednoduché zaoblené modely, současná paleta a jemné světlo. Vzhled ověřit na malé ukázce; stávající kresby přes `_draw()` nejsou automaticky prostorové modely.
- Oddělená 3D reprezentace přes `SubViewport` a jednu `Camera3D` s přepínanými režimy. Pohled čte [společný WorldState](world-state.md) přes typované snímky geometrie a poloh; nepřidává druhou simulaci, fyziku ani rozhodování o trasách. Souřadnice 2D převést do roviny XZ se společným měřítkem, výška je Y. Použít skutečné transformace lokomotivy a každého vagonu z `read_trains()` a polohy vozidel z `read_vehicles()`. Pohled nepřistupuje k interním kolekcím `Main` ani nevypočítává vlastní trasu; ovládání předává příkazům koordinátoru.
- Koleje a silnice vytvářet z existujících křivek a cest; krajinu z buněk, vodu z potoků a ploch. Statickou geometrii připravovat po částech a obnovovat po změně, načtení či Zpět/Znovu, nikoli celou každý snímek. Opakované pražce a stromy sdružovat přes `MultiMesh` po oblastech. Za jízdy průběžně synchronizovat hlavně polohy vozidel.
- Mosty potřebují odvozený výškový profil včetně nájezdů a prostoru pro auta pod nimi; tentýž profil použít pro kolej, soupravu i kameru. Tunely potřebují průjezdný vnitřek a otevřená ústí pod kopcem. Začít zobrazením existujících staveb, bez obecného výškového terénu a bez změny pravidel pohybu.
- Při 3D omezit kreslení 2D světa oddělením vykreslovacích vrstev či viewportů. Nepoužívat prosté `hide()` na herní objekty: viditelnost nyní ovlivňuje tunely, závory a reakce okolí. Simulace, ukládání, pauza a zvuky dál běží jednou; mimo 3D vypnout jeho vykreslování a synchronizaci. První prototyp nemění formát světa ani nepotřebuje ukládat 3D geometrii.

**Postup a ověření:**

1. **Ověření PC experimentu:** delší jízdy, složité stavby těsně u sebe, načtení různých kolejišť a změny ve 2D včetně Zpět/Znovu. Doplnit rozbor ojedinělých špiček snímku a velkých světů.
2. **Výkon a příprava:** podle větších tabletových benchmarků zrychlit společnou simulaci a odstranit dlouhé blokující vytvoření geometrie. Pak zopakovat stejné reálné scénáře a ověřit delší hraní s dítětem.
3. **Dokončení:** večer, úplné sezony, počasí, případné 3D Kino a začlenění kamery do běžného ovládání. S dítětem ověřit pohodlí kabiny a srozumitelnost přepínání. Stavění ve 3D případně navrhnout zvlášť.
Zůstat u Compatibility/OpenGL, bez Vulkanu. Omezit dohlednost, složitost modelů, světel a stínů; případně škálovat rozlišení samotného 3D obrazu, UI ponechat ostré. [Report](performance-report.md) uvádí 2D měření při přípravě 0.2.2 (jízda a posun: průměr 28,81 ms, P95 30,90 ms), nikoli měření současné verze nebo odhad 3D. Před experimentem obnovit výchozí měření; potom porovnat stejnou zátěž ve 2D a obou 3D kamerách, dobu přípravy, špičky, paměť a kreslicí volání. Výchozí cíl pro tablet: stabilních 30 FPS ve zvolené scéně, ověřit delším během. Měření na tabletu provádět s `-KeepInstalled` podle `AGENTS.md`.

Podklady Godotu: [SubViewport a kamery](https://docs.godotengine.org/en/stable/tutorials/rendering/viewports.html), [generování geometrie](https://docs.godotengine.org/en/stable/tutorials/3d/procedural_geometry/index.html), [MultiMesh a rozdělení do oblastí](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html), [vykreslovací vrstvy viewportu](https://docs.godotengine.org/en/stable/classes/class_viewport.html#class-viewport-property-canvas-cull-mask).
