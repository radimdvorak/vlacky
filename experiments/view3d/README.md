# 3D experiment pro PC a tablet

Samostatná scéna nad původní simulací: stavění ve 2D, prostorový nadhled a pohled z lokomotivy, auta i autobusu. Spouští se zvlášť a má vypnuté ukládání i kontrolu aktualizací. Stejný řadič `scripts/view3d/view_mode.gd` obsluhuje kameru, gesta a renderer ve hře i experimentu; experiment přidává vlastní lištu a pro měření připravuje geometrii synchronně před zahřátím.

Z kořene této větve spusť:

```powershell
.\tools\experiment-3d.ps1
.\tools\experiment-3d.ps1 -WorldFile "$env:APPDATA\Godot\app_userdata\Vláčky\world.json"
```

Druhý příkaz nejdříve zkopíruje uložený svět do temp. Experiment pracuje s kopií; změny v něm se neukládají. Obnovené vlaky se pro prohlídku rozjedou; začíná se ve dne bez počasí. Výchozí demo nabízí ovál, odbočku, soupravu, malou stanici, les, pole, potok, jezero tři domky, auto, autobus, přejezd, most nad silnicí a průjezdný tunel.

Godot lze předat pomocí `-Godot` či `GODOT_CONSOLE`; jinak se použije místní konfigurace nástrojů nebo PATH. Hlavní `main.tscn` a nastavení projektu zůstávají původní. Experimentální scéna je `res://experiments/view3d/experiment.tscn`.

Ovládání:

- **1 / Escape:** stavění ve 2D s původními nástroji. **2:** 3D nadhled. **3:** kabina vybraného vozidla.
- V nadhledu tažení levým tlačítkem posouvá, pravým otáčí kolem svislé osy; kolečko přibližuje. Posouvat lze také WASD.
- **Mezerník:** pauza. **R:** změna směru vybraného vlaku. **H:** zahoukání a případné vypravení vlaku. **J:** rozjetí/zastavení vybraného auta či autobusu. **V:** přepnutí první výhybky, pokud ji vlak neblokuje.
- Vozidlo vyber v horní nabídce nebo v nadhledu ťukni přímo na vlak, jeho připojený vagon, auto či autobus. Kabina sleduje čelo lokomotivy i při couvání; návrat do 2D obnoví předchozí posun a zoom.
- V kabině se rozhlížíš tahem prstu nebo myši se stisknutým levým či pravým tlačítkem. Pohled zůstává vůči vozidlu natočený i v zatáčkách; tlačítko **↶ Vpřed** dole nebo klávesa **F** ho vrátí dopředu. Přepnutí vozidla či pohledu rozhlížení vynuluje.

3D zobrazení obsahuje louku, les a pole, potoky a jezera, tři druhy domků, koleje, soupravy, volné vagony, základní stanice a silnice s pruhy. Stromy a obilí se sdružují po blocích a u infrastruktury ustupují. Pevné části vozidel a domků se slučují podle materiálu, pohyblivé závory zůstávají samostatné. Auta, autobusy, bedýnky, lidé a zvířátka přebírají skutečnou polohu a přepravu ze stejného modelu. Železniční a silniční mosty mají odvozené nájezdy a zábradlí; koleje, vozidla, náklad i kamera používají společnou výšku a sklon. Tunely mají otevřená ústí a vnitřek. Závory přebírají skutečný stav přejezdu. Jde o první prostorové zobrazení, složitější kombinace staveb ještě potřebují ověřit. Ve 3D se nestaví. Renderer čte [společný WorldState](../../work/world-state.md) přes typované záznamy a identifikátory; příkazy k ovládání předává simulaci. Geometrie se připraví při vstupu z 2D nebo po oznámené editaci, za jízdy se přenášejí polohy vozů. Nezobrazovaný viewport přestane kreslit, herní objekty zůstávají logicky viditelné.

Ověření a srovnání na PC:

```powershell
.\tools\experiment-3d.ps1 -Test       # izolované integrační scénáře
.\tools\experiment-3d.ps1 -Capture    # stejné scénáře se skutečným renderem a PNG
.\tools\experiment-3d.ps1 -Benchmark -Fixture regular # běžný provoz ve větším světě
# Srovnání rendererů: stejný obraz, stejný počet pixelů, jen jiný renderer.
.\tools\experiment-3d.ps1 -Benchmark -Fixture regular -RenderingMethod mobile -FixedFactor 1.0 -Uncapped
# 0, 1 a 6 zahrad ve 2D/3D; skutečné vykreslování a provoz, výstup pouze do temp:
godot --path . --script res://experiments/view3d/garden_benchmark.gd -- --output="$env:TEMP\vlacky-garden-results.json"
```

`-RenderingMethod` přepíná renderer jednoho běhu (`gl_compatibility`, `mobile`, `forward_plus`). `-FixedFactor` připne velikost 3D obrazu, aby oba renderery kreslily stejný počet pixelů. `-Uncapped` vypne pace displeje, takže se ukáže skutečná cena snímku místo obnovovací frekvence.

JSON report uvádí `"animal_model": "C"` pro současný model zvířat. Výchozí diagnostická měření se zvířaty před revizí `cf6108e` používala původní modely O. U archivních A/B měření je použitá varianta uvedená ve výsledcích. [Character Art IV](../../work/character-art-iv.md)

Blízký pohled na velkém světě: `--scene-breakdown` vypíše odhad trojúhelníků a draw calls hlavního průchodu podle druhů geometrie, `--close-tune` porovná výchozí LOD s kandidáty `hlod42`, `hlod36` a `thin28` (15 s pro `close` i `cab`, se skutečnou pojistkou). Na PC se k tomu přidá `--capture=<složka>` se snímky `close` pohledu:

```powershell
godot --path . --audio-driver Dummy --script res://experiments/view3d/benchmark.gd -- --world=<svet.json> --scene-breakdown --report=<temp>\breakdown.json
godot --path . --audio-driver Dummy --script res://experiments/view3d/benchmark.gd -- --world=<svet.json> --close-tune --capture=<temp>\close-tune --report=<temp>\close-tune.json
```

Na Androidu stejný profil spustí `-Profile close_tune` s `-WorldFile`; tlačítko je v nabídce u profilů velkého světa.

Testy, kopie světů, snímky a měření vznikají v systémovém temp; skript vypíše jejich cestu. `-Silent` vypne zvuk při ručním hraní, `-Wait` počká na zavření okna. [Současný výsledek PC experimentu](../../work/3d-pc-experiment.md). Běžná hra používá stejný řadič a renderer; samostatná scéna slouží k vývoji a měření.

Na připojeném Androidu:

[Člověk a králík se třemi LOD](../../work/3d-character-lod.md) mají samostatné statické porovnání: `& $env:GODOT_CONSOLE --path . --log-file "$env:TEMP\vlacky-characters.log" --script res://experiments/view3d/character_capture.gd -- "--capture=$env:TEMP\vlacky-characters"`. Stejná stanice a vlak se shodnými kamerami pro tři vynucené úrovně ve všech obdobích. Vznikne 24 snímků 3D, čtyři mapy a `characters.json`. Ve hře se úrovně přepínají podle velikosti modelu na obrazovce.

```powershell
.\tools\experiment-3d-android.ps1 -KeepInstalled
.\tools\experiment-3d-android.ps1 -KeepInstalled -Fixture regular -Profile tablet -Play
.\tools\experiment-3d-android.ps1 -KeepInstalled -PlayOnly # jen interaktivní prohlídka
.\tools\experiment-3d-android.ps1 -KeepInstalled -Fixture stress -Profile environment # počasí, večer a kabina s herní lištou
.\tools\experiment-3d-android.ps1 -KeepInstalled -Fixture stress -Profile camera # oddělený posun, zoom, otáčení a referenční materiály
.\tools\experiment-3d-android.ps1 -KeepInstalled -Fixture stress -Profile prepare # rozpis přípravy 3D krajiny po fázích
.\tools\experiment-3d-android.ps1 -KeepInstalled -Fixture regular -Profile details # původní vzhled / vzdálené drobnosti / textury ve stejném APK
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <serial> -Fixture regular -Profile gameplay -TimeoutSeconds 600 # parkoviště, depo a cestující
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <serial> -Fixture stress -Profile gameplay_hitch -TimeoutSeconds 600 # opakování depa, sklo a LOD
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <serial> -Fixture regular -Profile gameplay_rocks -TimeoutSeconds 600 # stejná krajina se skálami a bez nich
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <serial> -Fixture regular -Profile gameplay_playground -TimeoutSeconds 300 # bez hřiště, s jedním a se šesti
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <serial> -Fixture regular -Profile gameplay_garden -TimeoutSeconds 300 # bez zahrady, s jednou a se šesti
.\tools\experiment-3d-android.ps1 -KeepInstalled -Device <serial> -Fixture regular -Profile gameplay_christmas -TimeoutSeconds 900 # zima bez vánočního módu a s ním, den i večer, nadhled, kabina a řidič
# Opakování bez sestavení/instalace: doplň -Apk <předchozí.apk> -ReuseInstalled
# Delší ověření (30 s na pohled): -Profile tablet -LongRun
# Rozpis CPU při pevném kroku: -Profile tablet -FixedStep
# Druhý renderer v izolované sestavení: -RenderingMethod mobile -PictureFactor 1.25
```

`-RenderingMethod` a `-PictureFactor` platí jen při sestavení; `-Apk` a `-ReuseInstalled` běží bez sestavení. Připnutý faktor drží velikost 3D obrazu stejnou v obou sestaveních; profil `gameplay` si ponechá zařízení vlastní velikost a pojistku rozlišení.

Skript používá existující oddělenou aplikaci **Vláčky – měření** (`cz.vlacky.hra.benchmark`), aktualizuje ji přes stávající instalaci a ponechá nainstalovanou. Běžnou hru ani její kolejiště nemění. Zvuk benchmarku je vypnutý v jeho procesu; hlasitost zařízení a nastavení běžné hry zůstávají původní. Obecná oznámení Family Linku se nemění.

Souhrn jednoho pohledu jde v logu jako `BENCH_3D` a nejhorší snímek zvlášť jako `BENCH_3D_WORST`: Android zkrátí jednu zprávu na 1024 bajtů, takže souhrn musí do jednoho záznamu vejít.

Profil `camera` měří jedenáct scénářů s běžnou herní lištou: pět samostatných pohybů/pohledů, tři referenční varianty původních materiálů a tři diagnostické varianty (bez stínů, poloviční viewport, pauza). Diagnostické FPS nejsou nastavením běžné hry. Profil používá přibližně osm sekund na případ, bez `-LongRun` či `-FixedStep`. [Aktuální výsledky](../../work/3d-camera-performance.md).

Profil `prepare` zaznamená první stavbu 3D nového světa, čtyři opakované stavby a druhý nový svět (zvlášť první snímky mapy a 3D) s rozpisem fází `WorldView.build_phases`. [Aktuální výsledky](../../work/3d-preparation.md).

Profil `gameplay` přidává do světa `regular` nebo `stress` dvě parkoviště, dvě zaparkovaná auta, obsazená sedadla osobních aut a depo s vlakem na samostatné koleji. Používá běžné herní vykreslování s LOD a zapnutou pojistkou rozlišení. Každý pohled měří 18 sekund skutečně jedoucího provozu, řidiče v mlze 45 sekund; screenshoty pořizuje až mimo měřený interval. Nejde o porovnání ceny jednotlivých funkcí. `-FixedStep` ani `-LongRun` tento profil nepřijímá.

Profil `models` porovnává současné modely a návrhové auto, vagon a listnáč v pevném LOD 0 bez textur a s texturami. Osmnáct případů používá skutečně jedoucí dopravu, pevné základní rozlišení GPU (BXM faktor 1,25, A7 faktor 1,0) a vypnutou pojistku; varianty opakuje v opačném pořadí. Po vybraných případech pořídí skutečný snímek displeje mimo měřený interval. Volání: `-Profile models -Fixture regular -Device <adresa:port> -KeepInstalled -TimeoutSeconds 600`; pro zátěžový svět znovu použít stejné APK přes `-Apk <view3d.apk> -ReuseInstalled`. [Metoda a omezení návrhového experimentu](../../work/3d-model-textures-phone.md).

Profil `model_lod` přidává čtvrtou variantu s přepínáním tří LOD (24 případů), `model_lod_tune` měří jen současné modely a tuto variantu (12 případů). Auta a vagony sdílejí tři připravené meshe, listnáče se přerozdělují do prostorových MultiMesh dávek jednou za 250 ms. Jde o vývojový experiment mimo hru, včetně jeho omezení vzhledu a nákladu. [Pravidla, ladění a výsledky A7](../../work/3d-model-lod-tablet.md).

Profil `details` střídá tři varianty v nadhledu, kabině vlaku, autě, zoomu a kombinovaném pohybu: původní vzhled, samotné omezení vzdálených trsů a květin a obojí s texturami. Každý z patnácti případů obnoví stejný svět, zahřeje se při pauze a měří osm sekund skutečně jedoucí dopravy s běžnou herní lištou. Diagnostika dovoluje vynutit pokus i na neověřeném GPU; běžná hra ho na Androidu zapíná pouze na ověřeném PowerVR BXM-8-256. Tablet A7 čeká na samostatné ověření. [Postup](../../work/3d-detail-plan.md).

Na tabletu posouvá nadhled jeden prst, dva prsty přibližují a posouvají. V kabině jeden prst otáčí pohled do stran i nahoru a dolů; další prst ho neruší. Tlačítka nahoře přepínají 2D / nadhled / kabinu a nabídka vybírá vozidlo. Ve 2D se zachovávají původní dotyková pravidla hry. Prohlídka z nabídky benchmarku používá profil `tablet`: rozlišení 1280 × 768 na testovaném tabletu, jednodušší stíny a vypnuté MSAA; PC zůstává v původní kvalitě. Stíny mají kratší dosah a mohou být méně ostré zblízka. Srovnávací profily `original`, `no_msaa`, `no_shadows` a `balanced` zůstávají pro měření; poslední snižuje samotný 3D viewport na polovinu v obou rozměrech, UI zůstává ostré.

[Současné výsledky na tabletu](../../work/3d-tablet-experiment.md). Automatické měření používá tentýž kód jako PC a pro každý pohled nový svět ze stejného snímku; nepracuje se skutečným uloženým světem dítěte.

Velikost světa určuje `-Fixture demo|regular|stress`, případně tlačítka Malý / Větší / Zátěžový v tabletovém spouštěči. Oba větší světy mají oblast 2496 × 1728, osm kolejových tahů, čtyři výhybky, propojené silnice, lesy, pole a čtyři vesnice. `regular` obsahuje tři vlaky, osm aut a dva autobusy; `stress` pět vlaků, třicet aut a dva autobusy. Používají stejnou krajinu a skutečný herní formát JSON.

Výchozí benchmark zahřeje obraz při pauze a pak měří osm sekund normálního provozu na každý pohled. Větší světy přidávají také posun/zoom kamery ve 2D a 3D. Souhrn obsahuje počty vzorků, P95, maximum, CPU aktualizaci, vykreslovací fázi, dobu přípravy a skutečně ujeté vzdálenosti. Nový svět se před každým případem obnoví ze stejného snímku.

`-FixedStep` je diagnostika: vlaky, přejezdy a auta se posunují o 1/60 s na snímek a kontroluje se shodný průběh dopravy napříč kamerami. Jeho FPS nevyjadřují rychlost běžného hraní při nízkém výkonu. Starší měření navíc neobnovovalo jízdu aut po načtení, a proto je nelze přímo porovnávat s aktuálními výsledky.
