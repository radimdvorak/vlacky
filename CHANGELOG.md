# Novinky

[English](CHANGELOG.en.md)

Přehled změn podle vydaných verzí pro Android, Windows a Linux. Nové položky přibývají do části **Nevydáno**; při vydání se přesunou pod číslo verze. První odstavec verze je krátké shrnutí, které hra ukáže v nabídce aktualizace (nejvýše 140 znaků). Celá část verze tvoří poznámky vydání na GitHubu a smí mít nejvýše 2000 znaků.

## [Nevydáno]

- V nabídce Místa přibyla **Hvězdárna**: bílá kulatá věž s modrošedou kopulí, kterou postavíš, přesuneš a otočíš jako domek. V noci se její kopule velmi pomalu otáčí a okénka svítí; v zimě mají kopule i schod sníh. Ťuknutím Rukou se kopule otevře a podíváš se z hvězdárny na oblohu. Večer a v noci si ji postavičky mohou přát a dojdou k ní po chodníku, z dálky i vlakem nebo autobusem. Můžeš je tam večer a v noci i svézt autem, když ti u silnice zamávají. Chvíli se dívají nahoru nebo vejdou dovnitř a za chvíli zase vyjdou; postavičku tam můžeš i sám položit. Když je někdo uvnitř, svítí okénko ve dveřích a je v něm vidět postavička. Nově postavená Vesnička už jednu hvězdárnu má, na klidném okraji dál od lamp.

## [0.59.0] – 2027-01-01

Celá hra nově umí i anglicky, hlavní nabídka je přehlednější a tlačítko Zpět už hru nikdy omylem neukončí.

- Přehlednější hlavní nabídka: nový svět má vlastní tlačítko hned vlevo od ☰ (krajina s domkem a zeleným plusem) a otevírá jen pět obrázků světů, Prázdná louka má místo šipek obrázek louky. V nabídce ☰ zůstala nastavení – vzhled ovládání, jazyk a vzhled a výkon; pro dospělé je tam široký řádek se zámkem, který krátkým ťuknutím otevře stránku Zvuk, Aktualizace, Hlášení chyb, Posílání a Obloha (i Obloha se teď drží déle). Nový svět se dál potvrzuje a jde vrátit.
- Celá hra umí anglicky: v nabídce ☰ v sekci Jazyk / Language zvolíš Auto (podle zařízení, zeměkoule), Čeština s českou vlajkou nebo English s britskou vlajkou. Nabídky, hlášky při hraní, ovládání ve 3D, obloha i panely pro dospělé se přepnou hned, bez restartu, a volba se pamatuje na zařízení. Namluvená jména na obloze jsou zatím jen česky a v angličtině mlčí.
- Tlačítko Zpět na tabletu a klávesa Escape dělají na jedno stisknutí nejvýš jeden krok: zavřou otevřené okno nebo nabídku, pak kino, planetárium nebo řízení. Z 3D pak Zpět vede na mapu a na mapě už nic nedělá, takže hru nikdy omylem neukončí; odejdeš z ní tlačítkem nebo gestem Domů a hra se při tom uloží. Stahování aktualizace Zpět nezruší. Tlačítko podržené při stisku Escape se po puštění neprovede.
- Zpět po novém světě vrátí předchozí svět hned na první ťuknutí. Postavičky, které samy dojdou na hřiště, do zahrady nebo domů, a ten, kdo si vezme bednu s úrodou, už nepřidávají vlastní krok Zpět a nemažou Znovu.
- Otázka na nový svět ukazuje na tlačítku obrázek právě vybraného světa, nabídky vpravo nahoře se otevírají zarovnané s tlačítkem ☰ a britská vlajka má čisté okraje.

## [0.58.3] – 2027-01-01

Větší lesy v hotových světech, klidnější chůze postaviček ve 3D a první experimentální balíček pro Linux.

- Hotové světy Vesnička, Městečko a U vody mají o něco větší a souvislejší lesy.
- Když je ve 3D hodně chodících postaviček najednou, jejich chůze se už zbytečně nepřepíná mezi podrobnou a jednoduchou.
- Přibyl experimentální balíček pro Linux x86_64 ke stažení na GitHubu; rozbalíš ho, spustíš `./Vlacky.sh` a aktualizuješ ručně.
- Dospělý může i v Linuxu zapnout hlášení chyb (ve výchozím stavu je vypnuté). Funguje jen při spuštění přes `./Vlacky.sh`, který hře nepředá ostatní proměnné shellu. Podrobnosti jsou v zásadách ochrany soukromí.

## [0.58.2] – 2026-12-30

Plynulejší 3D v husté dopravě na tabletu a čistší napojování silnic s Mřížkou.

- 3D je plynulejší i v rušnějším světě: na tabletu méně škube, když jede hodně aut a vlaků.
- S Mřížkou se silnice čistě napojují v pravých úhlech, i kolmo na stávající silnici a na volném konci.

## [0.58.1] – 2026-12-30

Plynulejší 3D v rušnějších světech na tabletu a rychlejší, plynulejší příprava při prvním vstupu do 3D.

- 3D je na tabletu plynulejší i v rušnějším světě: krajina se kreslí s menšími nároky a zastínění pohromadě místo po stovkách kousků, takže obraz méně škube. U autobusu už otevřené dveře nezaseknou přepnutí detailů.
- První vstup do 3D je rychlejší: scéna se připravuje krok za krokem po malých kouscích za hláškou „Připravuji 3D krajinu…“.

## [0.58.0] – 2026-12-29

Nové návěstidlo s ramenem hlídá vlaky na trati a zlatý pás na mapě ukazuje, kam výhybka vede.

- Nové **Návěstidlo** v nabídce Železnice zastaví vlak, když je kousek před ním jiný. Postavíš ho ťuknutím těsně vedle koleje, dalším ťuknutím ho přepneš.
- Nastavený směr výhybky teď na mapě ukazuje výrazný zlatý pás, dobře viditelný i při oddálení pohledu.

## [0.57.0] – 2026-12-29

Nový svět může začít hotový: Vesnička, Městečko nebo U vody. A mapa plná chodících postaviček běží plynuleji.

- Nový svět umí začít rovnou hotový: v nabídce ☰ jsou vedle prázdné louky a náhodné krajiny nově **Vesnička**, **Městečko** a **U vody**. Domy, silnice, hřiště, vlaky i auta už stojí na místě a jezdí, pokaždé jinak – a všechno jde dál přestavovat.
- Tlačítko Zpět na telefonu a tabletu zavře otázku na nový svět, místo aby ukončilo hru.
- Mapa s mnoha chodícími postavičkami běží plynuleji a hra se nezadrhne, když se některá z nich vydá na cestu.
- Svět se uloží i tehdy, když vlak stojí koncem přesně na konci koleje za výhybkou.

## [0.56.0] – 2026-12-28

Auta se v terénu zablátí a umyjí v pěně u stanice. Vlaky si na výhybkách střídají směr a ve 3D ho ukážou zlaté kolejnice.

- Auto, autobus i náklaďák se při volné jízdě mimo silnici pomalu zašpiní od bláta, v zimě od rozbředlého sněhu. Bláto se ukládá s vozidlem.
- Zastav se špinavým vozidlem pod střechou čerpací stanice: zahalí ho pěna s bublinkami a za chvilku se leskne čistotou. Ve 3D se na mytí podíváš rovnou z kabiny.
- Čerpací stanice má ve 3D vyšší střechu, takže pod ni zajede i autobus a náklaďák, a sloupky už autům nestojí v cestě.
- Vlak, který jede sám, si na rozvětvení sám přestaví výhybku opačně, než jel naposledy – jednou jede rovně a příště odbočí. Když výhybku přestavíš sám, platí tvoje nastavení pro nejbližší průjezd.
- Nastavený směr výhybky je ve 3D vidět na zlatých kolejnicích, z nadhledu i z kabiny, ve všech ročních obdobích i v noci.
- Před rozvětvením se u sledovaného vlaku objeví velké šipky „Kam pojedeme?“ jako u aut. Ťuknutím na šipku výhybku nastavíš tam, kam chceš jet – i u vlaku, který zrovna nejede sám.
- Když vlak couvá vagony napřed přes výhybku, vagony i lokomotiva jedou vždy stejnou cestou.

## [0.55.0] – 2026-12-28

Svez autem postavičku, která na tebe u silnice zamává. Cestu k cíli ti ve 3D ukáže velká žlutá šipka.

- Svez postavičku: když řídíš osobní auto, občas ti někdo u silnice zamává a v obláčku ukáže, kam by chtěl jet. Zastav v oranžovém kolečku a nastoupí si. Cestu ti ve 3D ukazuje velká žlutá šipka před autem a v zeleném kolečku u cíle postavička sama vystoupí a jde si hrát, domů nebo na zastávku.
- Kdo se s tebou veze, uvidíš na kulatém obrázku u tachometru. Ťuknutím ho vysadíš i cestou, když je kolem bezpečno.
- Když postavička během tvé jízdy sama dojde na hřiště, na zahrádku nebo domů, jízda už se tím neukončí.

## [0.54.1] – 2026-12-28

Plynulejší jízda ve 3D: obraz méně cukne, když se poprvé objeví obláček s přáním nebo brzdící auto.

- Jízda ve 3D je plynulejší: obraz už tolik necukne, když se objeví nový obláček s přáním nebo když nějaké auto poprvé zabrzdí.

## [0.54.0] – 2026-12-28

Projížděj hromadami listí, sněhu a sena a vyraz autem přes louku tak daleko, jak budeš chtít.

- Při volné jízdě můžeš vyrazit přes louku i daleko od silnic a staveb. Už tě nezastaví neviditelná hranice.
- Tlačítkem ▶ pošleš zaparkované auto zpátky na volnou silnici i z velké dálky. Návrat ke kolejišti tě zavede zpátky ke stavbám.
- Na podzim občas objevíš u lesa hromadu zlatého listí, v létě u pole kupku sena a v zimě na louce závěj. Když do ní při volné jízdě vjedeš, měkce se rozletí a zašustí nebo udělá „puf“; auto jede klidně dál. Zvuk vypne přepínač Zvuky okolí.

## [0.53.0] – 2026-12-27

Kresli autem ve sněhu, na louce i v obilí, projeď se novými poli ve 3D a vyber autům cestu na křižovatce.

- Auto, autobus a náklaďák, které řídíš, nechávají na sněhu a na louce stopy pneumatik. Můžeš jimi kreslit třeba srdce nebo kolečko, vidět jsou ve 3D i na mapě a po pár minutách samy zmizí.
- Pole ve 3D vypadají jako pole: na jaře zelené osení, v létě husté zlaté obilí, na podzim řádky strniště a v zimě stébla vykukující ze sněhu.
- Když vjedeš do pole, obilí si pod koly lehne, tiše zašustí a za chvíli se zase zvedne.
- V okně Zvuk přibyl přepínač Zvuky okolí, který šustění pole vypne. Na úzkém telefonu je v okně zase vidět nadpis Seznam skladeb.
- Když ve 3D sleduješ auto, autobus nebo náklaďák, které jede samo, objeví se před křižovatkou velké šipky. Šipka tam, kam se vozidlo samo chystá, jemně svítí a dýchá. Ťuknutím vybereš, kam má odbočit; řídí, brzdí a dává přednost pořád samo. Bez ťuknutí jede jako dřív. Po křižovatce je chvilka bez šipek, aby bylo poznat, že další nabídka je nová.
- Na prázdné louce ve 3D už nechybějí trsy trávy a květiny.
- 2D mapa se při hře na více hřištích vykresluje plynuleji.
- Pauza teď zastaví i postavičky a zvířátka, která už někam jdou, nastupují, poskakují nebo mávají, a sjíždějící bedýnky. Po spuštění pokračují ze stejného místa a neztratí cíl své cesty.

## [0.52.2] – 2026-12-27

Plynulé řízení na křižovatkách mostů a volant, který se otáčí spolu s asistentem řízení.

- Na křižovatkách silničních mostů se ručně řízené auto, autobus ani náklaďák už nezasekne o neviditelné zábradlí a v zatáčce po něm plynule sklouzne.
- Když asistent řízení sám zatáčí, otáčí se podle něj i volant na obrazovce.

## [0.52.1] – 2026-12-27

Čitelnější silnice ve 3D u mostů a ramp, vypínání zvuků jízdy, obratnější řízení a semafory na mostech.

- V okně Zvuk přibyl přepínač Zvuky jízdy: ztiší motor a další zvuky řízeného vozidla, klaksony, houkání vlaků a ostatní zvuky zůstanou.
- Semafory a značky na silničních mostech a jejich nájezdech teď stojí ve výšce silnice: netopí se ve vodě ani se neztrácejí v náspu a na mostě je drží konzola vedle zábradlí. U vody a železničního mostu si sloupek popojede na lepší místo; kde na mostě žádné není, hra to napíše.
- Na zvednuté silnici u mostu už nevznikne přechod pro chodce, který by ve 3D nebyl vidět.
- Ruční řízení je obratnější: auta, autobusy i náklaďáky se vejdou do ostřejších zatáček a naklánění mobilu nebo tabletu reaguje dřív a výrazněji.
- Asistent řízení projede i ostrou zatáčku a křižovatku ve svém pruhu, také s autobusem. Když se před křižovatkou natočíš k boční silnici, odbočí na ni, i když volant držíš naplno.
- Blinkr už při ručním řízení nebliká na rovné silnici, když jen srovnáváš auto v pruhu.
- Auta a autobusy, které jezdí samy, projíždějí ostré zatáčky a křižovatky plynule, bez cukání a poskakování.
- Okna Aktualizace, Zvuk a Hlášení chyb se teď správně zobrazí i po otevření z 3D pohledu (dřív zůstala neviditelná a nešlo hru ovládat).
- Silnice ve 3D jsou lépe vidět u mostů a ramp: náspy se před nižší silnicí stáhnou, na strmých nájezdech už násep neprořezává asfalt ani čáry a z rubu otočené plochy na stromech, značkách a doplňcích mají správné nasvícení.

## [0.52.0] – 2026-12-26

Živější ruční řízení: Asistent řízení, snadné zastavování u zastávek a skladů, natáčení kol, jemné propružení, blinkry a zvuky jízdy.

- Když řídíš autobus nebo náklaďák, místo k zastavení u zastávky, konečné nebo skladu se na silnici rozsvítí: cestou k němu oranžově (ve 3D i se šipkou), a když stojíš dobře, zeleně. Zastavit teď stačí přibližně a u zastávky i z protisměru.
- Do autobusu, který řídíš, nastoupí i postavičky, které jen tak stojí u zastávky, třeba když je ve světě jediná. Vystoupí zase u jiné zastávky. Dveře jdou otevřít i při pomalém dojíždění a po přidání plynu se samy zavřou, jakmile všichni dojdou.
- S náklaďákem si teď u skladu naložíš i vyložíš bedýnky sám: stačí u rampy chvilku stát, nebo ťuknout na nové tlačítko s bedýnkou nad brzdou. Dalším ťuknutím jedou bedýnky opačným směrem. Když odjedeš dřív, rozjetá bedýnka se vrátí na své místo.
- Při řízení si můžeš nahoře zapnout Asistenta řízení. Jemně pomáhá držet pruh a projet zatáčku, zpomalí před překážkou, závorami, červenou, přechodem i autem vpředu a přibrzdí u zastávky nebo skladu. Plyn držíš pořád ty a stačí víc zatočit, aby tě nechal jet, kam chceš.
- Řízení je teď živější: přední kola se natáčejí podle volantu, vozidlo se v zatáčce jemně nakloní a na silnici samo bliká, když odbočuje na křižovatce, jede k zastávce nebo skladu, zahýbá na parkoviště či k čerpací stanici nebo zastavuje u krajnice. Tiše vrní motor, jinak zní silnice, tráva, sníh i prkna mostu a mimo asfalt se za koly dělají obláčky prachu nebo sněhu. Autobus a náklaďák mají vlastní houkačku a náklaďák při couvání tiše cinká.

## [0.51.0] – 2026-12-26

Příjemnější ruční řízení: volant, šipky i naklánění za jízdy a nový tachometr v km/h s barevným proužkem.

- Volant při ručním řízení je teď shovívavější: tah prstu do strany spolehlivě zatáčí stejným směrem i ve spodní části volantu, po puštění na chvíli podrží natočení pro pohodlné přiložení ruky a spodní část plynového pedálu jezdí pomaleji pro jemné popojíždění.
- Řídit se teď dá i bez volantu: šipkami vlevo a vpravo, které při držení plynule přidávají zatáčení a prst po nich může přejet z jedné na druhou, nebo na mobilu a tabletu nakláněním zařízení. Ťuknutím na tlačítko režimu řízení nahoře vpravo od pohledu se mezi volantem, šipkami a nakláněním přepíná i za jízdy a volba se pamatuje; u naklánění stačí ťuknout na lištu a nula se nastaví podle držení.
- Místo čtyř teček ukazuje při ručním řízení nový tachometr rychlost v km/h s barevným proužkem (červený jen skoro v plné rychlosti) a při couvání šipku.

## [0.50.0] – 2026-12-25

Rychlejší semafory, pevná kamera za vozidlem při ručním řízení a plynulejší chod větších světů s chodníky a poli.

- Semafory teď střídají barvy rychleji a po chvíli samy přejdou na další ramena i tehdy, když u křižovatky nikdo nečeká. Kde auto nebo postavička čeká, dostane zelenou bez dlouhého stání.
- Při ručním řízení auta, náklaďáku nebo autobusu ve 3D teď kamera pevně zůstává rovnou za vozidlem. Do pohledu z kabiny a zpět ji přepneš tlačítkem pohledu nebo klávesou C.
- Ve větších světech s více chodníky, přáními postaviček a poli teď hra běží plynuleji a méně škube; drobné řádky na vzdálených polích se ve 3D z velké dálky skrývají.

## [0.49.0] – 2026-12-25

Přibyl sklad s rampou pro náklaďáky, překladiště u stanice a klidná přání s bedýnkou u domů, zahrady i hřiště.

- V nabídce Silnice přibyl sklad s nakládací rampou pro náklaďák. Po položení má na rampě dvě bedýnky; náklaďák u něj zastaví a klidně si bedýnky naloží nebo vyloží. Autobusy sklad míjejí. Bedýnky můžeš Rukou přetáhnout na volné místo na rampě i zpět. Starší světy se převedou automaticky; po uložení je starší hra bez skladů už neotevře.
- Sklad blízko stanice se sám propojí jako překladiště (ukážou to jemné tečky na zemi i kroužek na značce skladu). Při zapnutých pomocníčcích u stanice si vlak a sklad klidně předávají bedýnky mezi vagony a rampou, odkud je odváží náklaďák i zpět.
- Domečky, zahrada i hřiště se teď občas klidně ozvou bublinkou s bedýnkou (o Vánocích s dárkem), když je ve světě bedýnka. Vždy jen jedno místo najednou a bez jakýchkoli úkolů či bodů; bedýnka po položení u dveří nebo branky zůstane ve světě a místo ji jen tiše přivítá jiskřičkami a radostí postaviček poblíž.
- Aktuální číslo verze hry je teď vidět rovnou vpravo nahoře po otevření nabídky ☰, bez nutnosti otevírat Aktualizace.

## [0.48.0] – 2026-12-25

Ve 3D můžeš řídit autobus i náklaďák. Svez cestující nebo nalož na korbu dvě bedýnky.

- Autobus i náklaďák ve 3D mají hladší zaoblený tvar jako dřevěné hračky, autobus dostal plné dveře na straně zastávky a v zimě má sníh na střeše.
- Dveře autobusu se ve 3D na zastávce i po ťuknutí na tlačítko dveří pomalu vysunou a rozjedou do stran, takže je vidět dovnitř.
- V nabídce Silnice najdeš náklaďák. Na mapě ho zastav ťuknutím na kabinu a Rukou přetáhni bedýnky na korbu nebo z ní.
- Když přidáš první autobus nebo náklaďák, auta čekající u zavřených závor zůstanou stát.
- Starší světy se převedou automaticky. Po uložení je starší hra bez náklaďáků už neotevře.
- Tlačítko dveří nad brzdou se u zastávky i na konečné zlatě orámuje. Až všichni nastoupí a vystoupí, zavři dveře a můžeš jet dál.
- Příjezd dalšího autobusu nepřeruší nástup do tvého autobusu. Hra si cestující uloží, i když ještě stojíš s otevřenými dveřmi.
- Auto si po načtení pamatuje, jestli stálo na mostě, nebo pod ním. Při ukončení řízení uvolní koleje vlaku.
- Projedeš i přes přejezd s výhybkou. Závory a ostatní auta počkají také na vlak na odbočce. Když už je auto na kolejích, vlak ho nechá přejet.

## [0.47.0] – 2026-12-24

Ve 3D teď můžeš řídit auto sám volantem a posuvným plynem – po silnici, louce, mostech i přes železniční přejezdy.

- Ve 3D můžeš řídit auto sám: v kabině auta ťukni na větší tlačítko s volantem na zeleném pozadí. Plyn je posuvný (čím výš prst, tím rychleji), vedle je brzda a couvání. Auto jezdí i po louce, o domy a stromy se jen jemně opře, přejede most nad vodou, podjede vysoký most a přes koleje jede jen po přejezdu. Když se závory zavřou kolem něj, samo popojede pryč.
- Když si auta nebo autobusy stojí v cestě, po chvilce se pomalu minou a jedou dál.
- Auta a autobusy teď lépe uvolňují přejezd, takže kvůli nim nezůstane stát vlak.

## [0.46.0] – 2026-12-22

Pozoruj oblohu z balónu ve dne i v noci a prohlédni si Slunce bezpečně přes sluneční filtr.

- Oblohu teď pozoruješ z balónu těsně nad střechami, takže ve výhledu nepřekážejí domy ani stromy. Ťukni do krajiny a balón tam pomalu dopluje.
- Pozorování oblohy jde otevřít i ve dne. Tlačítko má pak místo hvězdy sluníčko. Slunce je na denní obloze větší, aby se dalo snadno najít.
- Dalekohled umí ukázat Slunce: nejdřív nasaď tmavý filtr, potom uvidíš jeho povrch se skvrnami. Červené tlačítko ukáže velký obrázek Slunce. Povrch je složený ze skutečných snímků NASA z léta 2026, takže v jiné dny jsou skvrny jen ukázkové.
- U Slunce v atlasu přibylo tlačítko zatmění: přenese tě na 12. srpna 2026, kdy Měsíc zakryl Slunce.
- Postavičky spolehlivěji chodí po chodnících: chodník už nejde nakreslit přes plot zahrady nebo hřiště (hra to tiše odmítne a poradí obejít plot ke brance) a zahradu ani hřiště nejde postavit ani otočit tak, aby plot přeťal chodník. Chodníky, které se konce na oko dotýkají, se teď spojí i do T a do úhlu, postavička dojde domů i k domu, který je dál od chodníku, a když ji položíš na silnici nebo koleje, sama dojde k blízkému chodníku.
- Nové obrázkové ikony a palcové zóny: ve 3D je dole jedna řada tlačítek, vlevo v oválné pilulce nadhled a sledované vozidlo; pomaleji ukazuje želva a rychleji zajíc a tlačítko Prostředí má malé okénko právě venku.
- Při pozorování oblohy je vlevo dole Zpět a nad ním obrázková knížka atlasu; vpravo jsou pod kompasem souhvězdí se třemi stavy (vypnuto, spojnice, spojnice s obrázky), zvýraznění, dalekohled a kalendář s Měsícem. Stejný spodní Zpět je i v dalekohledu.
- Autobus a auto už se v ostré zatáčce ani před značkou STOP navždy nezablokují: auta se lépe drží stranou před zatáčejícím autobusem, a když se dvě vozidla přece jen zastaví navzájem, po chvilce se klidně minou a jedou dál.

## [0.45.0] – 2026-12-20

Na jaře, v létě a na podzim hraje mnohem víc klidné hudby a aktualizace jde nainstalovat, i když se svět nedá uložit.

- Jaro, léto a podzim mají mnohem víc hudby: v každém období se teď střídá 11 až 12 klidných skladeb místo čtyř a šest nových přibylo i do celoročního seznamu. Zimní a vánoční hudba zůstává stejná.
- Aktualizaci už jde nainstalovat i tehdy, když se kolejiště nedá uložit; původní svět zůstane zachovaný a hra na to předem upozorní.

## [0.44.0] – 2026-12-19

Najdi planety v obrázkovém atlasu, nech si je ukázat na obloze a prohlédni si je zblízka v dalekohledu.

- Při pozorování oblohy přibyl obrázkový atlas: ťukni vlevo na tlačítko se sluneční soustavou a dole se ukáže Slunce, všech osm planet v pořadí od Slunce, Měsíc, Polárka a Plejády. Ťuknutím na obrázek se pohled sám pomalu otočí tam, kde objekt je. Obrázek oka, obzoru nebo mráčku napoví, jestli je právě vidět.
- Z atlasu jde každou planetu, Měsíc, Polárku i Plejády rovnou otevřít v dalekohledu – nově i Uran a Neptun, které pouhým okem vidět nejsou. Na Slunce se dalekohledem nikdy nedíváme – atlas na to upozorní.
- V dalekohledu přibylo tlačítko s obrázkem planety: ťuknutím přepneš mezi skutečným pohledem, kde je planeta jen malá tečka, a velkým obrázkem.
- Když objekt zrovna vidět není, tlačítko s hodinami najde dobrou chvíli k pozorování. Obloha se na ni přesune, až když na ni ťukneš.
- Nové tlačítko se Saturnem v zaměřovači zakroužkuje viditelné planety, Měsíc, Polárku a Plejády přímo na obloze, dalším ťuknutím přidá i jejich jména. Kompas ukazuje směr k vybranému objektu.

## [0.43.0] – 2026-12-19

Postav automatické semafory pro auta i chodce a prohlédni si oblohu v libovolný den.

- V nabídce Doprava přibyl Semafor: ťukni na křižovatku se třemi nebo čtyřmi rameny a hra sama postaví semafory, které si barvy přepínají samy. Auta a autobusy zastavují na červenou a na přechodech poblíž se rozsvítí i panáčci pro chodce – postavičky počkají na zelenou a auta je pustí. Semafory jsou vidět v mapě i ve 3D a v zimě mají sněhové čepičky.
- Při prvním spuštění hra začíná právě teď venku: dnešní skutečné roční období, dnešní datum i skutečná denní doba — a v noci se kolem půlnoci nepřepne o den zpět. Stejnou volbu máš kdykoli v nabídce Prostředí tlačítkem „Teď“ (vlevo nahoře v panelu, s obrázkem okénka ven a hodinami): tlačítko přepne všechno na skutečný venek a tlačítko svítí zlatě, dokud „Teď“ platí. Volba období přitom dál funguje jako dřív (země i obloha se hned přepnou na vybrané období) a ruční volba části dne po „Teď“ dál nechá dnešní skutečné datum.
- Při pozorování oblohy přibylo pod dalekohledem tlačítko Měsíce: ťuknutím otevřeš pruh s datem a můžeš si prohlédnout oblohu i fáze Měsíce jiného dne — šipkami, tažením po barevném pruhu roku, obrázky ročních období, nebo návratem tlačítkem „Dnes“. Vybraný den zůstává aktivní i po návratu z pozorování, dokud sám nezměníš období nebo nezapneš „Teď“.
- Obloha s volbou „Dnešní datum“ teď počítá s letním časem i na zařízení nastaveném na jiné než středoevropské časové pásmo.

## [0.42.0] – 2026-12-17

Spolehlivější ovládání při pozorování oblohy a rozsáhlá vnitřní údržba hry.

- Po návratu z pozorování oblohy do kabiny se znovu ukáže tlačítko pro návrat pohledu dopředu.
- Prst držený na obrazovce při otevření pozorování oblohy už nezablokuje další otáčení pohledu v kabině.
- Otevírání pozorování oblohy hvězdičkou a návrat zpět jsou spolehlivější i při dotyku více prsty.
- Vnitřní úpravy hry, rozšíření automatizovaných testů a zdokonalení vývojových nástrojů.

## [0.41.0] – 2026-12-15

Prozkoumej skutečnou noční oblohu, objevuj obrázky souhvězdí a pozoruj Měsíc i planety dalekohledem.

- Ve 3D přibylo pozorování oblohy: za večera nebo v noci ťukni na zlatou hvězdu vpravo a rozhlížej se po skutečné obloze nad svou krajinou kolem dokola až do zenitu. Dvěma prsty přibližuješ, šipkou se vrátíš přesně tam, kde jsi hrál. Vláčky mezitím jezdí dál.
- Souhvězdí se dají objevovat dotykem: ťukni na Lva, Velkou medvědici nebo Oriona a na jeho hvězdách se jemně objeví krásný obrázek. Vybrat jde i Měsíc, planety a nejjasnější hvězdy.
- Malý kompas ukazuje světové strany a ťuknutím na sever najde Polárku.
- Dalekohled ukáže Měsíc s krátery, Jupiter s jeho čtyřmi měsíci, Saturn s prstenci, Venuši i třpytivé Plejády. Ťuknutím na planetu se otevře její velký obrázek. Na Slunce se dalekohled nikdy nepodívá, okulár se před ním zavře.
- Rodiče mohou v ☰ → Pro rodiče → Obloha zapnout malé názvy objektů a namluvené české názvy („To je Lev.“). Obojí je ve výchozím stavu vypnuté. Tamtéž jde vypnout kompas.
- Opraveno ťuknutí na sněhuláka postaveného hned vedle vánočního sněhuláka: teď se nakloní a dá se odnést.
- Postavičky už nestojí na sobě a nezaseknou se u dveří domu.
- Auta a autobusy se už nezaseknou u křižovatky s krátkou odbočkou.

## [0.40.0] – 2026-12-14

Na 3D noční obloze přibyla skutečná Mléčná dráha a planety s přirozenou viditelností podle soumraku, Měsíce a počasí.

- Přes jasnou noční oblohu se táhne skutečná Mléčná dráha, která se mění podle data, času, ročního období i polohy a dělá noční jízdy vláčkem ještě malebnější.
- Na skutečných místech oblohy svítí planety Merkur, Venuše, Mars, Jupiter a Saturn s přirozenými rozdíly jasnosti a odstínů; Venuše září jako Jitřenka před svítáním a Večernice po západu Slunce.
- Hvězdy, planety i Mléčná dráha se plynule objevují během soumraku a mizí za rozbřesku, za úplňku jsou jemnější a při mlze, dešti či hustém sněžení ustoupí.
- V nastavení pro rodiče (☰ → Pro rodiče → Obloha) lze Mléčnou dráhu i Planety kdykoli samostatně zapnout nebo vypnout; klasická obloha zůstává beze změny.
- Celá astronomická obloha funguje zcela offline a zachovává plynulý chod na slabších tabletech i zařízeních bez vlastních shaderů.

## [0.39.1] – 2026-12-14

Opravené zamrzání tlačítek ve 3D: menu, nastavení i tlačítka pohledu zase spolehlivě reagují na dotyk i myš.

- Ve 3D už nastavení Obloha, Zvuk, Aktualizace a Hlášení chyb spolehlivě reagují na myš i dotyk, kamera pod nimi nejezdí a po zavření hned zase funguje lišta.
- Tlačítka ve 3D — prostředí, pohled z ptačí perspektivy i z kabiny, otáčení a rychlost vozidla — reagují na dotyk stejně jako na myš a nepřepínají omylem skrytou mapu.
- Když se prst nebo myš ztratí cestou (přepnutí aplikace, dvě tlačítka najednou), ovládání se samo spraví dalším stisknutím místo trvalého zamrznutí.

## [0.39.0] – 2026-12-14

Na obloze jsou skutečné Slunce a Měsíc s fázemi, přibylo Ráno a volitelný automatický den a noc se světlem Měsíce.

- Ve 3D svítí Slunce a Měsíc na skutečných místech oblohy a Měsíc se postupně mění od novu přes srpek po úplněk, stejně jako venku.
- Nový režim Ráno: krajina se za úsvitu barví do růžova a lampy a okna ještě chvíli svítí.
- Tlačítko Automaticky nechá den pomalu plynout od rána přes den a večer do noci a zase dokola. Ruční volba Ráno, Den, Večer nebo Noc ho kdykoli vypne.
- Délka dne se může měnit podle ročního období: v létě dlouhé světlé večery, v zimě dlouhé noci.
- Noční krajina je malebnější ve 2D i 3D: studená modrá noc, měkce a teple svítící okna s příčkami, lampy, vlaky a auta a dobře čitelné koleje a cesty. Za úplňku je noc stříbřitě světlejší, za novu tmavší, ale pořád hratelná.
- Na jezírkách se v noci třpytí měsíční odlesk.
- Denní fáze se přepínají jednou řadou obrázků v nabídce Prostředí. Ve 3D je stejné tlačítko vpravo nahoře, v nadhledu i v kabině, a přepíná i roční období.
- Rodiče najdou v nabídce ☰ → Obloha pokročilé nastavení: délku automatického dne, zdroj času (herní, skutečný, vlastní datum), polohu na Zemi, styl Měsíce a hvězd a východ a západ Slunce i fázi Měsíce pro zobrazený den.
- Vše funguje bez internetu a zůstává plynulé i na slabších tabletech a telefonech, včetně zařízení bez podpory vlastních shaderů.

## [0.38.0] – 2026-12-13

Přibyl režim Noc a skutečná noční obloha s více než 5 000 hvězdami, které se mění podle ročního období a času.

- V nabídce Prostředí je teď vedle Dne a Večera i nový režim Noc: malebná tmavě modrá noční krajina ve 2D i 3D, kde dál svítí lampy, okna domků i světla vlaků a aut a krajina i stavění zůstávají dobře čitelné.
- Ve 3D ukazuje noční obloha přes 5 000 skutečných hvězd s různou jasností a přirozenými barevnými odstíny, proměnlivých podle ročního období, data a noční hodiny; první nejjasnější hvězdy se objevují už za večerního soumraku.
- V nabídce Prostředí lze kdykoli přepínat mezi astronomickou a klasickou oblohou; ve 3D je k dispozici i nenápadný sbalitelný panel pro vyzkoušení období, noční hodiny a stylizace hvězd.
- Hvězdná obloha funguje zcela offline bez přístupu k internetu a je optimalizovaná pro plynulý chod i na slabších tabletech a zařízeních bez podpory vlastních shaderů.

## [0.37.0] – 2026-12-13

Roční období se mohou sama střídat, kolotoč se roztočí s příchozí postavičkou a na hřiště i do zahrady se chodí vchodem.

- Roční období se v nabídce Prostředí mohou sama střídat: tlačítko Auto nechá krajinu, stromy i postavičky přejít z jara přes léto a podzim až do zimy a zpět. Tempo (rychle, normálně, pomalu) se ukáže jen při zapnutém Auto; ruční volbou období se automatika vypne.
- Když postavička sama přijde na kolotoč a sedne si, kolotoč se roztočí a pomalu zase zastaví, ve 2D i 3D.
- Postavičky teď chodí na hřiště a do zahrady vždy vchodem v plotě místo přes plot, a stejně tak z nich vchodem zase vycházejí.

## [0.36.0] – 2026-12-12

Postavičky i zvířátka ve 3D chodí, mosty jsou nižší a na tabletu ubylo záseků.

- Postavičky i zvířátka ve 3D teď chodí: při chůzi se hýbou nohy a tlapky a při zastavení postava plynule dosedne zpět do klidu. V dálce zůstávají v klidu jako dosud, aby hra zůstala svižná.
- Na Galaxy Tab A7 ubylo pravidelných záseků ve 3D při obnovování přání postaviček.
- Na Galaxy Tab A7 je 3D pohled shora plynulejší: kreslí se o něco měkčeji, kabina zůstává ostrá jako dosud.
- Mosty ve 3D jsou nižší a nájezdy kratší: vlak nad jinou tratí už nemusí tak vysoko a silnice s tratí nad jezerem vedou níž, stále dost vysoko nad loďkou s cestujícími i vztyčeným stěžněm.

## [0.35.0] – 2026-12-11

Všech 18 človíčků se obléká podle ročního období ve 2D i 3D, se zimními a vánočními doplňky. Vlak už nezajede za konec krátké větve.

- Všech 18 človíčků se ve 3D i na mapě obléká podle ročního období: na jaře a na podzim bundy, svetry a vesty, v létě někteří krátké rukávy, v zimě kabáty, šály, pletené čepice a rukavice a ke sukni teplé punčocháče. O Vánocích nosí vánoční čepici, i železničář. Barva oblečení, účesy, brýle a další poznávací znaky zůstávají stejné.
- Vlak už na krátké větvi u výhybky nezajede za konec koleje a svět jde uložit. Souprava rozkročená přes výhybku dál projíždí celá na delší vybranou větev.

## [0.34.0] – 2026-12-10

Zvířátka ve 3D vypadají jako ručně malované dřevěné hračky a pohled z jejich očí je přirozenější.

- Králíček, kočička, pejsek, želva a srnka mají ve 3D nový vzhled ručně malovaných dřevěných hraček. Stojí přímo na zemi, lávce i molu a ve vozidlech se vejdou vedle sebe.
- Pohled z očí zvířátka je v jeho přirozené výšce: želva se dívá nízko při zemi, srnka výš, i za jízdy.

## [0.33.0] – 2026-12-10

Plynulejší 3D hra, hlavně ve světech s hřišti, kde si hrají postavičky, a s plujícími loďkami.

- Ve 3D je hra plynulejší, nejvíc ve světech, kde si postavičky hrají na hřištích nebo kde po vodě plují loďky. Pomáhá to trochu i u železničních přejezdů a čekajících vlaků. Vzhled hry ani mapa se nemění.

## [0.32.0] – 2026-12-09

Postavičky mají různé obličeje, účesy a oblečení a s mnoha postavičkami je hra plynulejší ve 3D i na mapě.

- Postavičky mají různé obličeje, účesy a oblečení a svůj vzhled si pamatují po uložení, jízdě i Zpět/Znovu.
- S mnoha postavičkami je hra plynulejší ve 3D i na mapě.

## [0.31.0] – 2026-12-08

Postavičky ve 3D vypadají jako ručně malované dřevěné hračky a autobus už neuvázne v krátké slepé odbočce.

- Postavičky ve 3D mají nový vzhled ručně malované dřevěné hračky: větší hlavu s malovanýma očima a růžovými tvářemi, tuniku s krémovými lemy a zlatými knoflíky a oblé botičky. Ve vagonech, autech, autobusech i na loďce sedí stejně jako dřív a vánoční čepici nosí dál.
- Autobus už nezajede do krátké slepé odbočky, ve které by se neotočil, a nezasekne se tam se zádí v křižovatce spolu s čekajícím autem.

## [0.30.0] – 2026-12-06

Mřížka s úhly 45° pro šikmé ulice i stavby a vkládání přechodů jedním ťuknutím.

- Mřížka má třetí stav: ťuknutím se přepíná vypnuto, pravoúhlá mřížka a mřížka s úhly 45°. Silnice, lesní cesty a chodníky tak jdou rovně i šikmo po úhlopříčkách, chodníky u silnic je sledují a domky, zahrady, hřiště a lampy se u šikmé cesty natočí podél ní. Starší nastavení Mřížky zůstane zachované.
- Přechody pro chodce jedním ťuknutím: s nástrojem Chodník ťukni na silnici mezi chodníky (nebo před dveře domku či bránu zahrady) a po zvednutí prstu vznikne zebra s chodníčkem na druhou stranu. Při přiložení prstu se ukáže náhled; tažením kreslíš chodník jako dřív. Přechod jde smazat Gumou nebo vrátit Zpět.

## [0.29.0] – 2026-12-06

Stavební pomůcky (Mřížka, Magnet, chodníky u silnic), zimní sněhulák se Sněhošlápkem, sledování postaviček ve 3D a opravy provozu.

- Stavební pomůcky Mřížka a Magnet (nad tlačítky Zpět a Znovu, hra si nastavení pamatuje): Mřížka pomáhá kreslit pravidelné ulice a srovnat domky, zahrady, hřiště i řady lamp. Magnet přitáhne domek, zahradu či hřiště vchodem k cestě (při stavění i přesunu Rukou), zahradu přisune k domku zezadu nebo z boku a u chodníku přidá krátký přístupový chodníček. Lampy se přichytí i k chodníkům.
- Chodník u silnice: u nástroje Silnice přidá tlačítko chodník po jedné nebo obou stranách silnice, napojí ho v křižovatkách a přes potok ho převede po dřevěné lávce. Tahem po už položené silnici chodník doplníš; jeden krok Zpět ho celý vrátí.
- Sněhulák a Sněhošlápek v zimě: v nabídce Místa přibyl sněhulák (na ťuknutí se nakloní a zazvoní; mimo zimu roztaje na loužičku s kloboukem a mrkví). V nabídce Cestující přibyl zimní Sněhošlápek, který chodí, jezdí vozidly i loďkou a reaguje na dotyk.
- Sledování postaviček a zvířátek ve 3D: vybereš je mezi vozidly nebo ťuknutím v krajině a můžeš se dívat zblízka za nimi i z jejich očí (vlastní hlava, bublina i překážející karoserie či stěžeň se v prvním pohledu skryjí).
- Svižnější stavění a opravy: kreslení silnic u mostů reaguje rychleji, menu prostředí nemá pod volbou světla prázdné místo, postavička se zastaví před smazaným chodníkem a po Zpět nehledá zmizelý domek, autobus a auta se už nezaseknou v zalomené zatáčce slepé ulice.

## [0.28.0] – 2026-12-05

Vánoční mód s ozdobami a sněhulákem, hudba podle ročních období s nastavením zvuku, měkčí kouř i pára a opravy silnic.

- Vánoční mód: v zimě v prosinci se vlevo nahoře objeví tlačítko s hvězdičkou. Po zapnutí se stanice, domky, depa, krajina a náklad ozdobí vánočně, večer ozdoby svítí.
- Vánoční mód: u hřiště a chalupy stojí sněhulák, na který jde ťuknout (nakloní se a zacinká). Postavičky mají červené čepičky, z komínků obydlených domků stoupá bílý kouř a rolničky zazvoní při zapnutí módu i při rozjezdu vlaku.
- Hudba se mění podle ročního období: jaro, léto, podzim a zima mají vlastní skladby a v prosinci v zimě zní vánoční seznam s koledami. Výběr seznamu, hlasitost hudby a herních zvuků a vypnutí hudby najdeš v ☰ → Pro rodiče → Zvuk.
- Kouř z komínků obydlených domků i pára z lokomotiv (2D i 3D) jsou měkčí a nepravidelné, u lokomotivy se řídí rychlostí jízdy.
- Hra už nezamrzá při gumování silnice v místě, kde se těsně překrývá několik úseků.
- Téměř rovné pokračování silnice zůstává u křižovatky napojené, i když začíná těsně za ní.
- Krátký úsek silnice, který se vrací zpět na hlavní silnici, už nevznikne jako zkroucený pahýl, na kterém by uvízl autobus.
- Auta při výjezdu z autobusové točny plynuleji uvolňují cestu vozidlům za nimi.

## [0.27.4] – 2026-12-04

Plynulejší provoz i chování postaviček: auta se nezasekávají v ostrých napojeních a postavičky po hraní i plavbě klidněji čekají.

- Postavička, která si hraje a chce domů, ale ještě k němu nevede chodník, zůstane na místě a nevstává pořád dokola; po vystoupení z loďky už nejede hned zpátky na stejné molo.
- Auto, které po smazání kusu silnice zůstalo mimo vozovku, už neblokuje auta na okolních silnicích.
- Auta se už nezasekávají čelem proti sobě v místě, kde se okruh nebo silnice napojuje na jinou silnici pod velmi ostrým úhlem.

## [0.27.3] – 2026-12-04

Auta plynuleji projíždějí ostrými křižovatkami a méně se v nich zasekávají.

- Auta lépe odbočují v ostrých křižovatkách a už nezůstávají stát těsně před stopčárou.

## [0.27.2] – 2026-12-03

Auta plynuleji projíždějí křižovatkami se značkami a méně se zasekávají v kolonách.

- Na vedlejší silnici auta zbytečně nečekají na vůz z hlavní, který odbočuje jinam bez křížení jejich cesty.
- Auta se lépe vyprostí z těsných zatáček a kolon před křižovatkou a při odbočování si navzájem nepřekážejí.

## [0.27.1] – 2026-12-03

Technické vydání beze změn ve hře: balíčky se nově sestavují a podepisují na GitHubu.

## [0.27.0] – 2026-12-01

Nový pohled z loďky, kamera za plachetnicí se dívá rovně a Posílání světů jde bezpečněji přes vlastní server.

- Kamera za plachetnicí ve 3D se dívá rovně za lodí, už ne šikmo z boku.
- Nový pohled z loďky: stejně jako u ostatních vozidel přepneš tlačítkem pohledu dovnitř a pluješ s přídí před sebou.
- Pro rodiče: Posílání světů jde bezpečněji přes vlastní server autora hry; hra už v sobě nenese žádný přístupový klíč. Po vypnutí Posílání se už nic dalšího neodešle.

## [0.26.1] – 2026-12-01

Přehlednější spodní lišta s novou nabídkou Voda, sjednocenou Železnicí a Místy a pevnými ikonami kategorií.

- Spodní lišta má čtyři opticky oddělené bloky: Ruka, doprava a cesty (Železnice, Silnice, Doprava, Voda, Chodníky), svět a život (Cestující, Místa, Krajina, Prostředí) a Zpět/Znovu.
- Železnice spojuje koleje, opravy, gumu, přejezd, tunel, most, vlaky, vagony, stanice i depo do dvou přehledných řad; stejně přehledně jsou uspořádané i Silnice.
- Nová nabídka Voda spojuje potok, jezírko, tůňku, gumu, loďku a molo; Místa spojují domečky, hřiště, zahradu a lampy a Krajina zůstává čistě pro souš.
- Značky nesou název Doprava s novou ikonou dvojice značek; hlavní tlačítka všech skupin si drží svou pevnou ikonu kategorie.

## [0.26.0] – 2026-12-01

Auta na křižovatkách dávají přednost zprava a řídí se značkami, postavičky snáz najdou cestu a mola jdou stavět na více místech.

- Auta a autobusy na křižovatkách dávají přednost zprava. Když přijedou ze všech stran najednou, po chvilce jedno z nich pojede jako první. Před křižovatkou, kde musí počkat, plynule přibrzdí.
- Postavičky vyhledávají dostupné cíle a mohou si přát cestu vlakem nebo autobusem.
- Na jezero lze umístit více mol a snáze je natočit podle břehu.
- Nové tlačítko Značky: na křižovatku dáš hlavní silnici (další ťuknutí ji pootočí), STOP nebo je gumou odebereš. Auta z vedlejší silnice dají přednost hlavní, na STOP nejdřív zastaví. Při husté dopravě na hlavní po chvíli projedou i z vedlejší.
- Auto odbočující vlevo dává přednost protijedoucím, kteří jedou rovně nebo vpravo; v hustém protisměru po chvilce projede.
- Auto čekající na křižovatce svítí brzdovými světly a při odbočování bliká blinkrem, ve 2D i ve 3D.

## [0.25.0] – 2026-11-30

Plachetnice pluje i po potocích, míjí se v nových tůňkách, proplouvá pod zvýšenými mosty a při čekání ukazuje přesýpací hodiny.

- Plachetnice pluje i po potocích: položíš ji na potok a pluje po jeho ose, na rozvětvení si vybere větev a na slepém konci se v klidu otočí.
- Když potok ústí do jezera, loďky mohou plynule vplout do jezera i zpátky do potoka.
- Nová tůňka na potoce dává dvěma plachetnicím při míjení víc místa od sebe i od břehu. Loďka v tůňce může také počkat.
- Loďky si nechávají místo na křížení a u ústí potoka. Do obsazeného jezera vplují až po uvolnění.
- Ve světě může být až 16 tůněk; přerušené gumování vrátí i tůňku na potoce.
- Lávky, silniční a kolejové mosty nad potokem jsou vyšší. Plachetnice pod nimi ve 3D sklopí stěžeň a po proplutí ho zase zvedne.
- Vlaky a auta stoupají na mosty nad potokem po delším, mírném nájezdu a vagony leží na kolejích oběma nápravami. Krátká kolej končící u mostu zůstane nahoře na podpěře místo prudkého srázu.
- Šikmou lávkou loďka bezpečně propluje. Tůňka potřebuje volné břehy, přejezd, stanice i depo místo za nájezdem na most. Nový potok nebo jezírko nezvedne most do cesty stanici, depu ani přejezdu.
- Silnice nebo chodník podél potoka už loďce nezatarasí cestu.
- Loďka, která čeká, až se uvolní cesta, ukazuje přesýpací hodiny.

## [0.24.0] – 2026-11-29

Plachetnice veze dva cestující na lavičce, kreslí brázdu, ve 3D ukazuje praporek a jde sledovat pohledem nad zádí.

- Loďka veze až dva cestující. Sedí vedle sebe na lavičce na zádi, ve 2D i ve 3D, a hlavou se dívají k přídi.
- Čekající postavičky nastupují postupně, dokud je na lavičce místo. Na plném molu zůstane zbytek na palubě, dokud se místo neuvolní.
- Plachetnice ve 3D nese malou vlaječku v barvě cílového mola, když pro cestujícího pluje nebo ho veze.
- Ve 3D ťuknutím na plachetnici přejdeš na pohled nad zádí: kamera jede za ní a vidíš plachtu, oba cestující i vlaječku. Tažením se rozhlížíš a šipka vrátí pohled dopředu.
- Plachetnice je ve 3D v seznamu vozidel a sama z něj vybere pohled, když na světě není vlak ani auto. Tlačítko rozjetí nebo kotvy u ní funguje mimo zimu.
- Za loďkou se kreslí brázda i ve chvíli, kdy pluje pro cestujícího nebo ho veze.

## [0.23.2] – 2026-11-29

Plynulejší 2D mapa bez pravidelných záseků, přehlednější bublinky přání, průběh načítání 3D a plynulejší vyjíždění aut z parkoviště.

- Mapa ve 2D je plynulejší: zmizely pravidelné krátké záseky u jezer s moly a přestupujícími postavičkami a při přiblížení méně zatěžuje grafiku.
- Postavičky blízko sebe sdílejí bublinku stejného přání a různá přání se lépe rozestoupí.
- Zebry u šikmých přechodů přes silnici se teď kreslí do schodů podle směru chodníku (ve 2D i ve 3D) a auta zastavují před celou šířkou přechodu.
- Při otevírání 3D pohledu ukazuje karta průběh přípravy a dlouhé chodníky s několika smyčkami už načítání 3D nezaseknou.
- Auto, které couvá z parkoviště, se vrátí na stání a chvíli počká, když se mezitím blíží jiné vozidlo. Auto, které už stojí těsně před autobusem (třeba v uloženém světě), se teď rozjede a kolona za ním nezůstane stát.

## [0.23.1] – 2026-11-28

Ptačí pohled ve 3D je na telefonu Moto G73 plynulejší a ostřejší a stíny na zemi se po otevření 3D doplní rychleji.

- Na telefonech Moto G73 je ptačí pohled ve 3D plynulejší a ostřejší: stíny domků a stromů jsou namalované na zemi místo slunečního stínu, v kabině zůstává sluneční stín.
- Namalované stíny na zemi se po otevření 3D doplní zhruba do vteřiny místo několika vteřin.

## [0.23.0] – 2026-11-28

Postavičky samy cestují vlakem, autobusem i loďkou s přestupy, mají čitelnější bublinky ve 2D i 3D a 3D se otevírá rychleji.

- Postavičky teď za zahradou, hřištěm, domovem či lodičkou samy dojdou na zastávku, nádraží nebo molo, svezou se autobusem, vlakem i loďkou (včetně přestupů) a pak dojdou pěšky do cíle.
- Myšlenkové bublinky nad postavičkami mají tvar obláčku s kroužky přímo nad hlavou; při cestě s přestupem ukazují spoj s barevným praporkem zastávky a šipkou k cíli a v hloučku u zastávky se automaticky složí na výšku, aby se nepřekrývaly. Ve 3D se kreslí stejně čitelně jako na mapě a otáčejí se na kameru.
- Po vystoupení z vlaku či autobusu si postavička umí přát jít i domů; pasažér bez cíle v autobusu na nejbližší zastávce vystoupí.
- Večerní záře zadních světel autobusu v mapě teď svítí přesně na jeho zadních světlech místo uvnitř karoserie.
- Autobusy a auta už se nezaseknou na ostré křižovatce s mírnou zatáčkou, když jedno vozidlo čeká těsně u boku druhého odjíždějícího vozidla.
- Ve 3D už kopec tunelu při nízkém slunci nemá tmavé zubaté pruhy; stín do otvoru i na zem zůstává.
- Na tabletech s malovanými stíny se 3D otevře rychleji: stíny na zemi se dokreslí během pár vteřin po zobrazení a večerní stíny se připraví až při přepnutí na večer, bez zadrhnutí obrazu.

## [0.22.1] – 2026-11-26

Rychlejší 3D: po stavění se krajina překreslí zhruba třikrát rychleji.

- Ve 3D se krajina po úpravě světa překreslí rychleji: na tabletu zhruba třikrát, ve velkém světě za něco přes sekundu místo tří.

## [0.22.0] – 2026-11-25

Chodníky dostaly zebry, přechody přes koleje i lávky, postavičky dojdou k molu a 3D mosty přizpůsobí výšku povrchu pod sebou.

- Postavička u domku, na chodníku, louce i po příjezdu vlakem či autobusem může ukázat bublinku s plachetnicí a sama dojít po chodníku na molo. Z mola sejde po prknech na břeh ke hřišti, zahradě nebo domů a nikdy nezkracuje cestu přes vodu.
- Plavba se nabízí jen tam, kde funguje: v zimě, bez loďky, bez druhého mola nebo při plném molu bublinka zmizí a později se vrátí. Ve 3D se na prknech mola ukáže zlatý kroužek, když plavba funguje; ťuknutím tam postavičku pošleš.
- Chodníky se v mapě slévají do čistých křižovatek a napojí se i doprostřed jiného chodníku. Kolem nich neroste tráva, květiny ani stromy (ve 2D i 3D) a ve 3D leží pod silnicí, takže je asfalt nepřekrývá.
- Postavičky chodí plynuleji bez cukání do strany; ve 3D se otáčejí po směru chůze a při kroku lehce poskočí.
- Kde chodník kříží asfaltovou silnici, vznikne zebra — auto i autobus před přecházející postavičkou zpomalí a zastaví. Přes pozemní koleje vede dřevěný pěší přechod, kde postavička počká na projíždějící vlak.
- Přes potok vede dřevěná lávka s prkny a zábradlím, v zimě zasněžená. Přes hluboké jezero chodník nakreslit nejde; starší svět s takovou cestou zůstane průchodný po břehu.
- Ve 3D se mosty přizpůsobí povrchu pod sebou: nad potokem jsou nízké s krátkou rampou, nad chodníkem, silnicí, jezerem či jinou kolejí zůstanou dost vysoko pro postavičku, autobus, plachetnici i vlak. V těsném prostoru se rampa zkrátí jen k bezpečné výšce; silniční most přes jezero se zvedne nad stožár plachetnice a stojí na pilířích.

## [0.21.0] – 2026-11-24

Na jezírko postavíš dvě mola a plachetnice vozí postavičky mezi nimi; ťuknutím střídá čekání a plavbu, rukou ji přeneseš jinam.

- **Molo** najdeš ve Stavbách. Na jezírko můžeš položit dvě mola s různými vlaječkami a postavit na ně postavičky. Postavička na prknech si vybere druhé molo, ukáže bublinku s plachetnicí a vlaječkou cíle a čeká na loďku.
- **Loďka** je ve Stavbách: ťukni na jezero a plachetnice se položí na vodu; na souš nebo blízko břehu ji hra nepustí. Když na molu čeká postavička, loďka ji vyzvedne a odveze k molu z vlaječky; funguje v čekání i volné plavbě a po vylodění se vrátí ke zvolenému režimu.
- Po vylodění postavička nechce hned cestu zpět. Přenášení, koš, mazání mol, zima, pauza, uložení ani Zpět/Znovu ji neztratí; automatická jízda se neplete do Zpět/Znovu.
- **Dva režimy**: kotva znamená čekání, vlnky volnou plavbu. Krátké ťuknutí na loďku je střídá, tažení ji zvedne a přenese i na jiné jezero.
- Loďka pluje sama, pomalu zatáčí, vyhýbá se břehům a v úzkých nebo neprůjezdných místech klidně zastaví. Za jízdy kreslí jemnou brázdu, která u břehu a v dálce mizí.
- Trup zůstává celý na vodě i v ostrých zákrutech a při otáčení; když jezero zmizí pod rukou gumy, loďka hned zastaví. Na jednom jezeře pluje jedna; uložená rozjetá plavba po načtení pokračuje stejným směrem.
- Při tažení zůstane náhled loďky platný i na jejím vlastním místě; loďka se nepočítá jako překážka sama sobě.
- Když rozjetou loďku přeneseš na jiné jezero, nepluje dál po staré trase: na novém jezeře se rozhlédne a pluje po něm.
- Jezero nakreslené kterýmkoli směrem teď loďku přijme; zatáčející brázda už nepřesahuje na břeh, ani když se při plavbě změní její fáze.
- Když se svět uloží během čekání loďky na cestu, po načtení i po Zpět/Znovu čeká stejně dlouho a rozhoduje se stejně.
- V zimě loďka stojí na ledu jako přenosná hračka; na jaře se zase rozpluje. Poloha, směr i režim se ukládají a jdou vrátit přes Zpět.

## [0.20.4] – 2026-11-22

Plynulé štěrkové lože a kolejnice v zatáčkách, malebné okolí tratí a přání postaviček.

- Postavičky stojící na chodníku nebo jinde na zemi si teď také vymýšlejí přání: ukážou volné hřiště, zahradu, nebo cestu domů. Po skluzavce už nestojí v místě výjezdu, ale uhnou stranou.
- Bublinka přání zůstává vidět i během chůze za ním, jen je bledší, aby tolik nerušila.
- Bublinka ukazuje jen na hřiště nebo zahradu, kde je volno. Když je plno, postavička u dveří ani po příjezdu přání neukáže a cestující sám neodjíždí hned zpět. Obsazený domek si jiná postavička u dveří nebere za svůj a kráčející postavička si domek nevezme jen tím, že kolem něj projde.
- Koleje mají malebnější okolí: u tratí leží kamínky, trsy trávy a drobné květy, v mapě i ve 3D.
- Štěrk pod pražci ve 3D má zřetelnější texturu; v zatáčkách navazuje bez zelených mezer a kreslí se i u lamp.
- Kolejnice v zatáčkách plynule navazují; mezi úseky už neprosvítá štěrk ani louka.

## [0.20.3] – 2026-11-22

Plynulejší 3D nadhled: úspornější vzdálené lesy a klidná hladina jezer a řek při zoomu.

- Vzdálené lesy ve 3D se kreslí úsporněji: uvnitř hustých hájků jsou drobné zjednodušené stromy, okraje, mezery a všechny stromy zblízka zůstávají skutečné. Na tabletu je široký a bližší 3D nadhled plynulejší, vzhled zůstává zachovaný.
- Hladina jezer a řek ve 3D nadhledu je při oddalování a přibližování klidná; dřív se po ní přelévaly světlé a tmavé pruhy.

## [0.20.2] – 2026-11-22

Plynulejší 3D pohled: odstranění pravidelných záseků při vykreslování krajiny.

- Ve 3D už obraz neškube pravidelnými záseky při pohledu na krajinu; nejvíc to bylo znát na tabletu.
- Velké světy s rozsáhlými lesy se ve 3D vykreslují rychleji: v dálce je uvnitř hustých lesů méně stromů, okraje lesů a všechny stromy zblízka zůstávají.

## [0.20.1] – 2026-11-21

Postavičky dojdou k chodníku i přes volnou krajinu a najdou cestu i ke vzdálenějšímu hřišti nebo zahradě.

- Postavičky zkusí dojít i do vzdálenější dostupné zahrady nebo na hřiště, když k bližšímu místu nevede chodník.
- Postavička s přáním může dojít k blízkému chodníku přes volnou krajinu, také ze stanice nebo zastávky.
- Když někdo obsadí cíl postavičky, zůstane po příchodu poblíž a nepřeskočí do vzdálené stavby.

## [0.20.0] – 2026-11-21

Nakresli si vlastní jezírko a projeď se malebnější 3D krajinou.

- V nabídce Krajina můžeš nakreslit jezírko jedním tahem. Když se vrátíš blízko začátku, hra spojí břehy obloukem.
- Rybníky a jezera ve 3D mají jemně zaoblené břehy, i když je v zimě pokryje led.
- Barevné záplavy na louce ve 3D mají přirozenější, nepravidelný tvar místo pravidelných kruhů.
- Pole ve 3D mají vyznačené brázdy a trochu nepravidelné řádky, silnice mají úzkou prachovou krajnici.
- Kmeny stromů ve 3D mají přirozenější tvar: u země jsou o něco širší, nahoru se mírně zužují a mají jemně proměnlivý odstín. Nejvíc je to vidět z kabiny a z auta.

## [0.19.1] – 2026-11-21

Plynulejší 3D v mlze na tabletu.

- V mlze běží 3D na tabletu plynuleji: obraz je v mlze o něco měkčí, protože mlha stejně skrývá detaily.

## [0.19.0] – 2026-11-21

Plynulejší velké město s mnoha auty a malovaná louka v 3D s plynulým přechodem do dálky.

- Velké město s mnoha auty běží na tabletu plynuleji: při pomalejším snímku se provoz počítá jedním delším krokem místo dvou, takže hra zbytečně nezpomaluje sama sebe.
- Krajina v 3D dostala malované plochy: louka už není jedna zelená plocha, ale barevné záplavy, které se mění s teplou krajiny a s blízkostí lesa.
- Zelená deska, na níž svět stojí, už není poznat: louka plynule přechází do dálky a obzoru, bez rovné hrany.

## [0.18.0] – 2026-11-20

Auta občas tankují u nové čerpací stanice. Postavičky po načtení kolejiště dojdou tam, kam měly namířeno.

- Nová čerpací stanice v nabídce Silnice. Projíždějící auto občas zastaví u stojanu a pak jede dál. Ve 2D má stanice průsvitnou stříšku. Po ťuknutí na stojan poskočí hadice a prodavač zamává. Stanice potřebuje volné místo mimo kolej a přejezd.

- Postavička, která právě šla po chodníku, po uložení a načtení kolejiště nezůstane stát: pokračuje do stejného cíle (hřiště, zahrada, domek, nástupiště). Totéž platí pro Zpět a Znovu.

## [0.17.1] – 2026-11-19

Postavičky dojdou domů po chodníku, vystoupí i na plném nástupišti a nestojí jedna v druhé.

- Postavička, která po chvíli hraní na hřišti nebo v zahradě začne chtít domů, dojde k domku sama po chodníku, pokud nějaký vede od hřiště či zahrady ke dveřím. Bez domu, který by patřil jí, najde si volný domek a přesune se do něj.
- Cestující vystoupí i na plném nástupišti: stojí pak tam, kde je místo, a dostane se z vlaku i autobusu.
- Zahrada: postavička, která skončila s zaléváním, zůstane v zahradě a po chvíli také ukáže, že chce domů.
- Bedýnku s úrodou, kterou si postavička na nástupišti vzala, přivede zpět tlačítko Zpět.
- Když postavička dojde na hřiště a místo už někdo zabral, vybere si jiné volné nebo ustoupí stranou; nestojí jedna v druhé.
- Postavička si nevezme bedýnku s úrodou, když dítě právě něco dělá; jeho Zpět tak nepřijde o rozdělanou práci.

## [0.17.0] – 2026-11-19

Chodníky, příběhy postaviček s autobusem, parkující auta, ovoce v zahradě a nové skladby pro každé roční období.

- Nové menu Chodníky s Chodníkem a Gumou: chodníky se kreslí mezi stavbami, ukládají se a při kreslení se ukážou kroužky, kam jde napojit začátek a konec (nástupiště, dveře, brány, konce chodníků).
- Postavička s přáním (hřiště, zahrada, domů, jiná stanice nebo zastávka) po chvíli sama dojde po chodníku, který vede k ní i k cíli; z nástupiště stačí chodník o kus dál.
- Příběhy postaviček fungují i s autobusem a točnou: zastávky, točny i stanice mají vlaječky vlastní barvy a postavička nastoupí a vystoupí u cíle.
- Auta občas samy zajedou na parkoviště, postojí a vycouvají. Na přejezdu se zablokovaný vůz může vycouvat a pustit vlak; protijedoucí vozidla se v zatáčce nezasekávají.
- Ovocné stromy v zahradě zrají a zalévají se; ťuknutím na plody vypadne bedýnka s jablky. Bedýnku na nástupišti si vezme postavička nebo zvířátko.
- Nové skladby Jarní ráno, Zlaté listí a Sněhové zvonky; hudba se při změně období přepne na skladbu daného období.

## [0.16.0] – 2026-11-19

Stanice mají vlaječky, postavičky cestují vlakem na přání a mávají na projíždějící vlaky.

- Každá stanice má na střeše vlaječku vlastní barvy (2D i 3D). Postavička na nástupišti, odkud vede kolej k jiné stanici, ukáže bublinku se stanicí a vlaječkou barvy cíle. Když tam zastaví vlak, postavička nastoupí (i bez pomocníčků) a na cílové stanici vystoupí. Kdo na cíli vystoupí, přeje si pak hřiště nebo zahradu (jsou-li ve světě), aby ho dítě odneslo. Cíl cesty se ukládá. Cesta je jen přání: dítě může postavičku kdykoli odnést jinam.
- Postavička nebo zvířátko na nástupišti, postavička na lavičce na hřišti a králíček na volném místě zamávají (poskočí a pohoupou se) na vlak, který jede kolem; stojící prázdný vagon se ve 2D zhoupne. Děje se to vzácně, nejvýše jedna najednou, jen ve viditelné části světa a ne při pauze, kreslení ani přenášení.
- Silnici jde napojit i na krátký kousek cesty, který zbyl před autobusovou točnou; točna se při tom už nezbarví červeně.

## [0.15.0] – 2026-11-19

Pomocníčci u stanice, vlak jezdící sám a chytřejší auta: zpomalují za pomalými, v zatáčkách a předjíždějí.

- Na stanici s automatickým odjezdem se objeví odznak s mávající postavičkou vedle hodin. Ťuknutím na něj se zapnou pomocníčci: když vlak zastaví, cestující z vagonů vystoupí na nástupiště a lidé i zvířátka z nástupiště nastoupí do prázdných vagonů. Vlak na ně počká, ruční zastavení vlaku platí vždy. Zapnutí se ukládá.
- Auta jedou za pomalejším vozidlem jeho rychlostí a drží odstup (třeba za autobusem). Do zatáček zpomalují podle toho, jak jsou ostré, a před odbočkou na křižovatce brzdí. Když je cesta rovná a v protisměru volno, auto pomalejší vozidlo předjede. Na lesní cestě se auta ve 3D houpají o něco méně.
- Vlak může jezdit sám: po ťuknutí na vlak se vedle tlačítek rychlosti objeví čtvrté tlačítko se smyčkou (stejné i v řádku vozidla ve 3D). Zapnutý vlak se rozjede, u stanice i na konci koleje deset sekund počká a jede dál, na konci koleje se otočí. Když ho zastavíš rukou, zůstane stát, dokud ho znovu neťukneš. Zelená smyčka na lokomotivě ukazuje, že jede sám; ukládá se.

## [0.14.0] – 2026-11-18

Kolotoč, cesta postaviček domů, rostoucí mrkev v zahradě, lesní cesta u mostů a nový přepínač FPS.

- Lesní cesta se u mostu a u asfaltové křižovatky chová správně: dirt nezakrývá palubu mostu ani křižovatku, ve 3D jede po nájezdu nahoru spolu se silnicí a auta tam nezpomalují.
- V nabídce ☰ → Vzhled a výkon je nový přepínač FPS: vlevo nahoře ukáže FPS a ve 3D i velikost 3D obrazu v procentech obrazovky. Pamatuje si ho zařízení.
- Na hřišti je malý kolotoč: roztočí se ťuknutím nebo tažením, sám pomalu zastaví a vozí na sobě postavičku.
- Postavička, kterou se dotkneš, odpoví malým pohybem a zvukem; pokaždé jinak.
- Ve 3D se dá postavička poslat i do volného domku: ťukni na jeho dveře a jde dovnitř.
- Postavička, která po chvíli hraní na hřišti nebo v zahradě začne chtít domů, ukáže bublinku s domkem (i ve 3D s obrázkem domečku). Vynes ji zpátky ke dveřím a zmizí uvnitř.
- Bublinka ukazuje její vlastní dům: jakmile postavička stojí před domkem, je to její domov.
- Přání se střídají: postavička si postupně přeje hřiště a zahradu, ne pořád to samé.
- Záhony v zahradě samy dorůstají: klíček, lístky a pak zralá mrkev. Voda jim pomáhá, ale není potřeba.
- Zralou mrkev vytáhneš ťuknutím na záhon a vypadne z ní bedýnka, kterou odvezeš vlakem, autem i autobusem.
- Ve 3D se dá na mrkev ťuknout a bedýnka ukazuje, že v ní něco je.
- Silnici lze napojit k autobusové točně: napojí se na příjezdovou silnici kousek před ní a točna se při tom už nezbarví červeně.

## [0.13.0] – 2026-11-17

Vozidla jdou zrychlit i zpomalit, přibyla hrbolatá lesní cesta a ve 3D se postavičky rozhýbou a přesunou ťuknutím.

- Protijedoucí auta a autobusy se v ostré zatáčce už navzájem nezastavují; míjejí se každé ve svém pruhu.
- Auta a autobusy vjedou do točny i při obsazené zastávce a počkají za autobusem ve smyčce, místo aby stála před ní.
- Starší mosty s „vlastní řekou“ se při načtení napojí na potoky: voda pod mostem teď plynule navazuje a nemá useknuté břehy.
- Ve 3D lze ťuknout na postavičku nebo zvířátko: poskočí. Ťuknutí na houpačku nebo na dítě na ní ji rozhoupe.
- Ve 3D jde postavičku přesunout bez tažení: ťukni na ni, ukážou se zlaté kroužky u volných míst (houpačka, skluzavka, lavička, záhon) a ťuknutí k jednomu ji tam pošle. Tam si zahraje jako ve 2D.
- Každé vozidlo jde zrychlit nebo zpomalit: ťukni na vlak či auto a vedle oka se objeví tlačítka Pomaleji a Rychleji (pět stupňů). Stejná tlačítka jsou i v řádku vozidla ve 3D; rychlost se ukládá.
- Nová Lesní cesta v nabídce Silnice: kreslí se jako silnice a navazuje na ni, ale je hnědá s kolejemi a kameny. Auta na ní zpomalí a ve 3D se na hrbolech houpají (v zimě je cesta zasněžená).

## [0.12.0] – 2026-11-17

Postavičky chodí do domků a zalévají v zahradě, houpačka se sama houpe a lampy stojí na hřišti.

- Postavičku nebo zvířátko přenes na domek: dojde ke dveřím a zmizí uvnitř (jeden obyvatel, otevřené dveře). Ťuknutím na domek vyjde; obyvatel jde s domkem a po smazání domku zůstane na louce.
- Postavička před domkem ukáže bublinku s hřištěm nebo zahradou, ale jen když takové místo ve světě je. Při oddálení bublina roste.
- V zahradě postavička na záhonu pomalu obejde záhon s konví a zalévá ho (v zimě se jen projde); na lavičku se posadí.
- Na hřišti se postavička na houpačce sama houpe asi osm sekund a posadit se lze i na lavičku.
- Lampy mají na hřišti tři patice, dvě u stromků a jednu u lavičky: přichytí se, jdou s hřištěm a večer svítí.
- V zimě je voda zamrzlá: potoky i jezírka mají ve 2D i 3D světlý led s prasklinkami a třpytem.

## [0.11.4] – 2026-11-17

Točna, parkoviště a zastávka autobusu se k silnicím chovají stejně v obou směrech stavění.

- Točna a parkoviště se nepostaví tam, kudy už vede jiná silnice, a silnice se kolem nich neprotáhne. Dřív to platilo jen jedním směrem.
- U zastávky autobusu jde stavět silnice těsněji: překáží jen nástupiště a jeho boky, ne silnice, u které stojí. Odbočka od silnice musí začít dál než autobus u zastávky popojíždí, a nevyhovující místo se podbarví.

## [0.11.3] – 2026-11-17

Silnice se kreslí klidněji a překážka, která je blokuje, se podbarví červeně.

- Silnice se při kreslení vyhladí do klidnější křivky a skoro rovné tažení se narovná. Domek a silnice drží stejný odstup bez ohledu na pořadí stavění.
- Když silnice nejde postavit, překážka (domek, zastávka, lampa, stanice, tunel nebo kolej) se podbarví červeně už při kreslení a po puštění ještě chvíli svítí.

## [0.11.2] – 2026-11-16

Den a večer řídí světlo krajiny ve 2D i 3D, lampy večer svítí a vzhled ovládání je v nabídce ☰.

- Vzhled ovládání (Auto / Světlý / Tmavý) je nová řada v nabídce ☰ a mění jen tlačítka a panely. Světlo krajiny ve 2D i 3D určuje jedině Den/Večer, takže tmavé zařízení už ve dne nekreslí noc.
- Lampy ve 2D večer zřetelně svítí a zalévají okolí teplým světlem.
- Hudba se při večeru ani tmavém vzhledu sama neztlumuje.

## [0.11.1] – 2026-11-16

Silnice se napojují přesně a skryté drobné smyčky i překryté úseky se samy sjednotí.

- Kresba silnic i auta používají stejná přesná napojení. Starší kolejiště se při načtení samo sjednotí; opravný nástroj není potřeba.

## [0.11.0] – 2026-11-15

Zahrádka se dvěma stromy a záhony, lampy podél cest, oblé postavy a souvislé silnice ve 3D.

- Ve Stavbách je zahrada s nízkým plotem, ovocnými stromy, dvěma záhony, lavičkou, sudem a konví. Lze ji přenášet, otáčet a mazat; funguje Zpět/Znovu i ukládání. Rostliny mění barvy podle období a v zimě zahradu pokryje sníh. Zalévání a sklizeň se chystají.
- Ve Stavbách jsou lampy: pokládej je jednotlivě nebo tahem v pravidelných řadách podél silnic a kolejí. Večer osvětlí okolí i projíždějící vozidla a v zimě mají sněhovou čepici. Lze je přenášet, otáčet, mazat a vracet přes Zpět/Znovu; umístění se ukládá.
- Lampy v mapě mají drobnější podobu shora a jemnější záři, aby nezakrývaly kolejiště. Pohodlně se vybírají i při oddálení.
- Zatáčení v kabině auta a autobusu je plynulejší: kamera se do zatáčky začne natáčet o chvilku dřív a plynule se zarovná s vozidlem, místo aby se prudce trhla.
- Vrata depa se ve 3D správně odsouvají při příjezdu a odjezdu lokomotivy.
- Člověk a králík mají ve 3D oblejší podobu zblízka a jednodušší siluetu v dálce. Barvy a přeprava zůstávají stejné.
- Postavy ve stanici stojí na nástupišti a nepropadají se do něj; plošina ve 3D odpovídá své velikosti v mapě.
- Silnice ve 3D už v zatáčkách nemají mezery, kterými z kabiny prosvítala krajina. Souvislé je i značení uprostřed vozovky.
- Téměř napojený konec silnice se správně propojí s křižovatkou. Auta se umějí bezpečně uvolnit i z takového vzájemného zablokování ve starším uloženém světě.

## [0.10.0] – 2026-11-15

Autobusová točna, dětské hřiště se skluzavkou a houpačkou a plynulejší kamera za vozidlem.

- V nabídce Silnice je zelená autobusová točna na volný konec cesty. Autobus plynule objede strom, zastaví u přístřešku pro cestující a vrátí se opačným pruhem. Točna funguje ve 2D i 3D, v zimě má sníh a strom se mění podle období.
- Prázdnou točnu lze přenášet a odstranit; obsazená počká, až vozidlo odjede. Její umístění i cestující se ukládají a lze je vrátit přes Zpět/Znovu.
- Odmítnuté odhození obsazeného parkoviště či depa už nezablokuje další dotyk.
- Čekající cestující na točně se ve 2D nepřekrývají s autobusem ani mezi sebou.
- Ve Stavbách je hřiště se dvěma věžičkami, lávkou, skluzavkou a houpačkou. Vezmi na něj cestující na výlet, nech je sklouznout nebo je pohoupej. Funguje ve 2D i 3D a mění se podle ročního období.
- Hřiště lze přenášet i s postavičkami, otáčet a vracet přes Zpět/Znovu. Při smazání zůstanou cestující na zemi; při načtení pokračují v rozjetém sklouznutí.
- Hřiště má menší věže, houpačku, skluzavku i schody; lavička a stromy lépe odpovídají ostatním objektům krajiny.
- Kamera zpoza vozidla ve 3D se v zatáčkách a na rampách otáčí plynuleji a nepřeskakuje.
- Lesy ve 3D tvoří přirozenější nepravidelné hájky s jemnějšími odstíny. Denní světlo má mírnější kontrast mezi sluncem a stínem.

## [0.9.4] – 2026-11-14

Rychlá tlačítka 2D a 3D, velké přepínání ptačí pohled/kabina a smazání výhybky gumou.

- Nahoře jsou dvě rychlá tlačítka **2D** a **3D**; zvýrazněné ukazuje, kde právě jsi. 3D tlačítko otevře naposledy použitý 3D pohled.
- Dole ve 3D se velkými tlačítky přepíná mezi ptačím pohledem a kabinou; ostatní tlačítka dole jsou také větší.
- Výhybku přepneš ťuknutím kdekoli na její zlatou trasu i na kolejnici, kam se přepne. Gumou na ni ťuknutím smažeš jen výhybku, kolejnice zůstanou.
- Tlačítka, která k sobě patří, jsou u sebe a od ostatních je odděluje větší mezera: nahoře pohled, pauza a nastavení, dole ruka, nástroje a Zpět/Znovu, ve 3D vozidlo a jeho ovládání.

## [0.9.3] – 2026-11-13

Kamera nad vozidlem lépe sleduje mostní nájezdy a hra po návratu rychleji najde nové verze.

- Po návratu do hry se nová verze ověří i bez čekání šest hodin. Rychlé přepínání oken kontrolu neopakuje a hraní dál neruší žádné automatické dialogy.
- Kamera zpoza vozidla drží stejný odstup a natočení i při stoupání a klesání přes most a míří více na cestu před vozidlem.

## [0.9.2] – 2026-11-13

Rodič může zapnout posílání dokončených světů (šifrovaně) a tlačítka Pro rodiče chrání podržení.

- V části Pro rodiče v nabídce ☰ přibylo Posílání: po zapnutí se dokončený svět před vytvořením nového pošle na pozadí do soukromého úložiště rodiče. Svět se před odesláním zašifruje veřejným klíčem, takže ho přečte jen rodič; posílá se jen svět, verze hry a náhodné číslo zařízení.
- Tlačítka Pro rodiče (Aktualizace, Hlášení chyb, Posílání) reagují až po delším podržení, aby je dítě nepřepnulo omylem.

## [0.9.1] – 2026-11-13

Kamera zpoza vozidla, otáčení vozidel a přehlednější nabídka ☰ rozdělená do tří řad.

- Nabídka ☰ je rozdělená do tří řad: Nový svět, Vzhled a výkon a Pro rodiče (Aktualizace, Hlášení chyb).
- V dolní liště kabiny přibyla dvě tlačítka: pohled zpoza vozidla (třetí osoba, pamatuje se) a otočení vozidla. Vlak se vydá opačným směrem, auto se otočí do protisměrného pruhu, pokud je tam volno.

## [0.9.0] – 2026-11-13

Parkoviště, depo, cestující v autech a skály oživují vlastní kolejiště ve 2D i ve 3D.

- Parkoviště se třemi stáními, živým plotem a květinami najdeš v nabídce Silnice. Auta na ně přenes Rukou; celé parkoviště lze přesouvat i s nimi.
- Depo ve Stavbách má otevírací vrata. Souprava do něj zajede a uvnitř zmizí; ťuknutím ji znovu vypravíš. Před zavřenými vraty vlak počká.
- Do stojícího osobního auta, i zaparkovaného, posadíš až dva cestující nebo zvířátka. Ve 3D jsou zblízka vidět přes průhledná okna.
- Skály v Krajině střídají tři podoby. Přenášej je, otáčej a odstraňuj jako domky; v zimě mají sníh a ve 3D se v dálce zjednodušují. Při stavění ustoupí kolejím, silnicím, vodě a budovám.
- Nové předměty i jejich obsah se ukládají a funguje Zpět/Znovu. Lesní stromy ve 3D už neprorůstají do stání parkoviště.
- Ve velmi hustém kolejišti mohou kabiny a mlha na slabších tabletech místy zpomalovat; automatické snížení rozlišení dál pomáhá.

## [0.8.1] – 2026-11-13

Detailnější auta, nákladní vagony a listnáče ve 3D jsou dostupné na všech platformách.

- Nové modely s jemnými texturami a třemi úrovněmi detailu nyní používá i PC, telefon a ostatní tablety. Při přetížení dál pomáhá automatické snížení rozlišení.

## [0.8.0] – 2026-11-13

Rozjezd a zastavení vozidel ve 3D, opravené závory a malebnější modely a stíny na Galaxy Tab A7.

- Trojúhelník vedle obrázku vozidla rozjede vybraný vlak, auto nebo autobus, čtvereček ho zastaví. Funguje v kabině i nadhledu; ostatní provoz pokračuje.
- Závory ve 2D i 3D vedou rovnoběžně s kolejemi také na šikmých přejezdech. Auta i autobusy před nimi zastavují s celou karoserií.
- Na Galaxy Tab A7 mají auta, nákladní vagony a listnáče zblízka oblejší tvary a jemné textury. V dálce se ve třech úrovních zjednodušují; zachovávají své barvy, skutečný náklad i sezony.
- Domky a stromy na Galaxy Tab A7 mají stíny předkreslené na zemi, večer protažené a za zataženého počasí jemnější.
- První příprava detailnější krajiny na A7 trvá déle. Hustá mlha může i s automatickým snížením rozlišení místy zpomalovat; její další ladění pokračuje.

## [0.7.3] – 2026-11-12

Pestřejší domky, plynulejší vstup do 3D, prostorový sníh, výběr kabin a pestřejší lesy ve 2D.

- Domky mají několik barevných variant stěn a střech (stejné ve 2D i ve 3D, podle místa), takže sousední domky nejsou všechny stejné.
- Ve 3D mají domky a stanice jemně tmavší spodek stěn a stín pod okrajem střechy, takže působí uzemněněji a malovaněji.
- Při vstupu do 3D po úpravě kolejiště hra už nezamrzne na čtvrt vteřiny: příprava krajiny se rozloží do několika snímků pod hláškou „Připravuji 3D krajinu…“.
- Opakovaný vstup do 3D po úpravě kolejiště je rychlejší: přepočítá se jen krajina v místech, kde se něco změnilo.
- Při zpomalování si 3D samo sníží rozlišení; ostrost vrací opatrněji, až má výkonovou rezervu i pro podrobnější obraz.
- Ve 3D sněží v prostoru, takže vločky správně reagují na jízdu a rozhlížení z kabiny.
- Mezi kabinami aut, autobusů a vlaků lze přepínat přímo za jízdy přes obrázky vozidel v jejich barvách.
- Pohled dopředu v kabině vrací tlačítko s vlaštovkou.
- Terč ve 3D nadhledu zaměří postavené kolejiště, aniž by přepnul do mapy.
- Lesy ve 2D mají mezi listnáči také jehličnany a keře, s květy na jaře a sněhem v zimě.
- V nadhledu se lépe vybírají jedoucí vozidla: krátké ťuknutí otevře kabinu auta, na které prst dopadl, i když mezitím popojede.

## [0.7.2] – 2026-11-12

Přepnutí ze sledovaného vagonu do kabiny lokomotivy už nevyvolává zbytečné hlášení chyby.

## [0.7.1] – 2026-11-12

Ostřejší 3D na tabletu i telefonu, plastičtější stromy a stíny na tabletu, tráva i při přiblížení.

- Na slabších tabletech mají stromy a domky ve 3D nadhledu protažený stín směrem od slunce, i když se skutečný stín kreslí jen v kabině.
- Při přiblíženém 3D nadhledu je vidět tráva a květiny kolem místa, na které se díváte; z dálky zůstávají skryté.
- Koruny stromů a jehličnany mají tmavší spodek a světlejší vršek, takže působí plastičtěji.
- Na Galaxy Tab A7 a Moto G73 je 3D v širokém nadhledu a v kabině lokomotivy ostřejší (na telefonu v plném rozlišení displeje), když se kamera nehýbe; při tažení a přibližování se obraz na okamžik změkčí, aby zůstal plynulý.

## [0.7.0] – 2026-11-12

Krásnější a ostřejší 3D krajina s oblohou, stromy a vodou, plynulá i na tabletu.

- Nová ikona hry s dřevěným vláčkem a světlou oblohou.
- 3D krajina má vyvážené světlo: tráva a střechy se nepřesvětlují, sluneční strany jsou teplé a stíny chladné.
- Louka, les a pole mají ve 3D sytější a navzájem odlišnější barvy.
- 3D krajina má barevnou oblohu podle denní doby a počasí a vzdálená země měkce mizí v obzoru, bez ostré hrany.
- Stromy a domy mají tmavší místo pod sebou, takže lépe stojí na zemi.
- Ve 3D lesích rostou listnaté stromy, jehličnany ve skupinách a keře; na jaře kvetou, na podzim mění barvy.
- Louka má trsy trávy, květiny a měkké skvrny; rozložení trsů a květin odpovídá mapě.
- Voda ve 3D má písečný břeh, světlou mělčinu a tmavší, jemně lesklou hloubku; náspy jsou sytější.
- Ve 3D mají pole dřevěné ploty a živé ploty.
- Domky mají kresbu střešních tašek a dřeva a pod kolejemi je vidět štěrk. Vzdálené trsy a květiny ustupují, aby obraz zůstal plynulý.
- Na slabších tabletech zůstává 3D plynulé: ve 3D nadhledu se stíny nekreslí, v kabině a při jízdě autem ano; kmeny a keře stín nevrhají.
- Oprava: po vypnutí „3D stíny“ už se celá 3D scéna nezačerná.
- 3D obraz je ostřejší: na PC se kreslí v pixelech okna a na ověřeném telefonu s grafikou PowerVR BXM-8-256 ve vyšším rozlišení než dřív. Na PC se 3D hrany vyhlazují (MSAA 2×).

## [0.6.4] – 2026-11-11

Stabilnější 3D pohled se zapnutými stíny na některých telefonech.

- Na dotčených telefonech se stíny přizpůsobí automaticky, aby hra při vstupu do 3D nebo přibližování nepadala.
- Pokud jste stíny vypnuli, můžete je znovu zapnout v nabídce hry.

## [0.6.3] – 2026-11-11

V nabídce lze vypnout 3D stíny a volba zůstane uložená.

- Přepínač „3D stíny: ano/ne“ funguje v mapě i při prohlížení krajiny a kabiny. Při potížích se 3D lze stíny vypnout ještě před jeho otevřením.

## [0.6.2] – 2026-11-11

Dobrovolné hlášení chyb pomůže s opravami hry.

- V nabídce hry lze povolit odesílání technických údajů o chybách a pádech; uložené kolejiště ani obrázky se nepřikládají.

## [0.6.1] – 2026-11-10

Opravená instalace aktualizací přímo ze hry na Windows.

- Stažená aktualizace se na Windows správně otevře v instalátoru, také z cest s mezerami a diakritikou.
- Při přechodu ze starší verze na Windows stáhněte MSI ze stránky vydání a spusťte ho ručně. Původní hru není potřeba odinstalovat.

## [0.6.0] – 2026-11-10

Volitelný 3D pohled, jízda z vozidel a plynulejší velká kolejiště.

- Tlačítko Pohled přepíná mapu, 3D krajinu a kabinu vlaku, auta či autobusu. Hra začíná v mapě, kde se dál staví; provoz je společný pro všechny pohledy.
- Ťuknutí na vozidlo či připojený vagon ve 3D otevře jeho kabinu. Tahem se lze rozhlížet, tlačítko Vpřed vrací pohled dopředu.
- 3D krajina zobrazuje lesy, pole, vodu, domky a stanice, průjezdné mosty a tunely. Respektuje roční období, večer, déšť, sníh a mlhu.
- Připravená 3D krajina se při opakovaném přepnutí používá znovu; první příprava je asi dvakrát rychlejší a hra během ní ukazuje informaci o přípravě.
- Plynulejší pohled na celé velké kolejiště při oddálení, úspornější kontrola odstupů aut a opravené zpomalování večerního 3D.
- Plynulejší posun, přibližování a otáčení 3D krajiny se zachovanými stíny i detaily modelů.

## [0.5.2] – 2026-11-10

Plynulejší provoz aut ve velkém kolejišti a volba Šetřit baterii v nabídce ☰.

- Auta jezdí plynuleji i ve velkém kolejišti s mnoha vozidly.
- V nabídce ☰ lze zapnout Šetřit baterii: hra běží na stálých 30 snímcích, tablet méně hřeje a pohyb je rovnoměrnější.

## [0.5.1] – 2026-11-10

Výrazně plynulejší hra ve velkých kolejištích s mnoha vlaky a auty.

- Plynulejší hra ve velkých kolejištích s mnoha vlaky, auty, přejezdy, silnicemi a domky.

## [0.5.0] – 2026-11-08

Hudební panel s hlasitostí, zasněžené stanice, mosty nad silnicemi a aktualizace Windows přes MSI.

- Oko pro sledování vozidla se objevuje nad tlačítkem Ruka, mimo vybraný vlak nebo auto.
- Výběr vozidla i oko se po pěti sekundách skryjí. Zapnuté sledování pokračuje; další dotyk výběr obnoví.
- Také výběr domečku s ovladačem otáčení po pěti sekundách zmizí. Během přenášení, otáčení nebo držení oka se výběr neschová.
- Při uspání tabletu nebo přechodu na pozadí se hra i hudba pozastaví. První dotyk nebo kliknutí obnoví hraní bez jiné akce. Windows při přepnutí do jiného okna pokračuje.
- Aktualizace Windows lze stáhnout a spustit přímo ze hry přes instalátor MSI. Před instalací se kolejiště uloží a hra se zavře.
- Stanice obou velikostí mají v zimě zasněžené střechy. Sníh přibyl také na zábradlí mostů a hrany tunelů.
- Most lze natáhnout po koleji a prodlužovat za konce. Auta projedou pod ním i bez řeky; staré mosty s potokem jej zachovají.
- Nástrojem Most nebo Přejezd a ťuknutím na stavbu ji přestavíš na druhou variantu. Nad vodou přejezd nevznikne.
- Tunel lze v Ruce prodlužovat i s vlakem uvnitř. Při oddálení se vybere bližší ústí; skrytý vlak ani cestující nepřevezme dotyk. Po puštění zůstane vidět nová délka i tvar tunelu.
- Hudba má horní tlačítko s přeškrtnutou notou při tichu. Nabízí název a číslo skladby, uloženou hlasitost, ztišení a další skladbu; panel se po chvíli skryje.
- Skladby se střídají po jednom přehrání, plynule a bez opakování stejné skladby za sebou. Hra začíná náhodně vybranou skladbou.
- Auta si při delším vzájemném čekání v křižovatce bezpečně předají přednost a uvolní krátké spojovací úseky.
- Nová velká stanice má dvě bedýnky vedle sebe, třetí nahoře uprostřed a dva cestující naproti; malá zastávka dvě bedýnky a jednoho cestujícího. Z hromádky se bere nejdřív horní bedýnka.

## [0.4.0] – 2026-11-08

Autobusy, počasí, stavění pod vozidly a přenášení i mazání celých vlaků.

- V nabídce Silnice přibyly autobusy a zastávky s čekajícími cestujícími.
- Autobus u zastávky na své straně počká 10 sekund a sám odjede; ťuknutí na předek ho vypraví dřív.
- Do stojícího autobusu se vejdou dva lidé nebo zvířátka. Lze je ručně vysadit, přenést do vlaku a vše vrátit tlačítkem Zpět.
- Zastávku i obsazený autobus lze přesouvat a odnést do koše; svět si je pamatuje i po novém spuštění.
- V nabídce Prostředí si vyber počasí nezávisle na ročním období i denní době. Déšť, sníh a jemná mlha přicházejí plynule a neovlivňují jízdu.
- Pauza zastaví pohyb počasí; volba se ukládá a funguje pro ni Zpět i Znovu.
- Koleje lze dostavovat i pod vlakem nebo autem. Tažení nástrojem Koleje už místo stavění neuchopí vozidlo ani náklad ve vlaku.
- Uchopený objekt doprovází jemný obrys, u vlaku kolem celé soupravy. Neplatné místo se odliší barvou; Escape zruší přenášení.
- V Ruce lze zvednout celý vlak za lokomotivu a položit ho i na oddělenou trať. Náhled kontroluje místo pro všechny vagony a zachová náklad i cestující.
- Celou soupravu lze odnést do koše a vrátit přes Zpět. Neplatné položení nebo zrušení přesunu obnoví původní polohu, jízdu i čekání ve stanici.
- Při pauze hra dovolí displeji automaticky se uspat podle nastavení tabletu. Pokračování ve hře jej znovu udržuje zapnutý.

## [0.3.0] – 2026-11-08

Přehledná horní lišta s pauzou a aktualizacemi, spolehlivější stavění a ukládání kolejiště.

- Úpravy a mazání kolejí u výhybek už nemohou zanechat kolejiště, které nejde uložit.
- Odbočky silnic se spolehlivě připojí i po dalších úpravách okolních silnic.
- Zpět a Znovu po spojení kolejí zachovají původní napojení výhybek.
- Escape zruší rozkreslenou kolej, odbočku, opravu i gumování; následné uvolnění už nic nezmění.
- Nové tlačítko Pauza nahoře zastaví vlaky, auta i odpočítávání ve stanicích. Stavět a posouvat pohled lze dál; ▶ obnoví jízdu.
- Horní tlačítka jsou přehledné samostatné ikony: pauza, zaměření kolejiště a nabídka ☰.
- Hra kontroluje aktualizace i během delšího hraní, nejvýše jednou za šest hodin. Oranžová tečka na ☰ upozorní na novou verzi; ve Windows nabídka otevře její vydání s instalátorem.
- Při pokládání vlaku, auta a cestujícího je před puštěním vidět budoucí místo. Náhled reaguje na provoz i při nehybném prstu a jde zrušit Escape. Obsazené místo nebo chybějící trať ukáže obrázková odezva přímo v krajině.
- Ťuknutí na vozidlo už samo neposouvá kameru. Sledování se zapíná ikonou oka u vybraného vozidla; přidržení vlaku doprovází vyplňující se kroužek.
- Při napojování se zvýrazní cílová kolej či silnice. Po vložení předmětu se krátce rozsvítí Ruka a ukáže návrat do hraní a posouvání.
- Kreslení silnic v rozestavěném kolejišti reaguje svižněji při opakovaných úpravách náhledu.

## [0.2.2] – 2026-11-08

Plynulejší kolejiště, rychlejší mosty a stavění a spolehlivější provoz u přejezdů i výhybek.

- Auta dávají vlakům přednost na přejezdech. Vlaky už nebrzdí kvůli autům na sousední silnici ani autům ponechaným po smazání silnice.
- Auto už na přejezdu jej dokončí i po ťuknutí na zastavení. Místní pojistka mu dovolí odjet, než přijede vlak; zachováno je čekání před obsazeným výjezdem a skupinou blízkých přejezdů.
- Průjezd více vlaků výhybkami najednou už nevyvolává dlouhé zamrznutí hry.
- Větší kolejiště s auty, vlaky, tunely a mosty se vykresluje plynuleji, včetně jízdy a posouvání obrazu.
- Při posouvání lesa a polí se okolí připravuje postupně. Drobná stavba už zbytečně neobnovuje dekorace v celé krajině.
- Načítání většího kolejiště i vracení úprav už neopakuje stejnou obnovu sítí; pole se připravují rychleji.
- Náhled při kreslení silnic a potoků reaguje svižněji, včetně průběžných mostů a přejezdů.

## [0.2.1] – 2026-11-08

Plynulejší provoz většího kolejiště, ukládání na pozadí a instalátor pro Windows.

- Vlaky a auta rychleji vyhodnocují provoz; vzdálená vozidla už nezatěžují kontroly u každé koleje.
- Průběžné ukládání probíhá na pozadí. Před uspáním, zavřením nebo aktualizací se poslední dokončená úprava bezpečně dopíše.
- Ukládání je méně časté: změny se slučují po 2 s klidu, nejvýše jednou za 10 s; pohyb a pohled se zachytí zhruba po 30 s. Nezměněné stojící kolejiště se zbytečně neukládá.
- Windows mají instalátor MSI: hra se objeví v nabídce Start, nová verze nahradí starší a uložené kolejiště zůstane i po odinstalaci.

## [0.2.0] – 2026-11-07

Vláčky nově pro Windows, pohodlnější silnice, režim Ruka a plynulejší kolejiště.

- Nově ke stažení také pro Windows 10/11 (64 bitů): stačí rozbalit ZIP a spustit Vlacky.exe.
- Slepé konce silnic mají při kreslení kroužek a přitahují tah. Napojené silnice se plynule prodlouží nebo spojí do okruhu.
- Silnice tvoří jednu vrstvu: tah po hotové vozovce ji nezdvojuje, odbočení a krátká spojení tvoří průjezdné T i X. Blízké křižovatky se spojí do jedné.
- Uzavřený tah využije hotové úseky a smyčka zůstane přesně napojená. Těsné překryvy a malé zamotané smyčky se nepostaví.
- Žlutá značka v náhledu ukazuje napojení, červená upozorní na těsný oblouk, překryv nebo překážku.
- Nový režim Ruka: první tlačítko vlevo. Jeden prst posouvá svět a hraje si s předměty, nic se omylem nepostaví ani nesmaže. Hra v něm začíná a po vložení předmětu se do něj vrací.
- Ťuknutí na vlak nebo auto v Ruce ho začne sledovat kamerou. Kino (druhé ťuknutí na Ruku) skryje lištu a kamera klidně střídá jedoucí vozidla.
- Při přenášení předmětů včetně auta do koše zůstává kamera na místě. Sledování vozidla ukončí také ruční zoom a návrat ke kolejišti.
- Kolejiště s více tunely a výhybkami je plynulejší, hlavně na tabletu.

## [0.1.0] – 2026-11-07

První vydání pro Android s aktualizacemi přímo ve hře.

- Kreslení kolejí s výhybkami, mosty, tunely, gumou a opravou; vlaky, vagony, stanice, náklad a cestující.
- Silnice s křižovatkami, přejezdy a mosty; osobní auta jezdí vpravo a čekají na vlaky.
- Generovaná krajina s lesy, poli, jezery a potoky; malování krajiny, domečky, roční období, večer a hudba.
- Nový svět → Aktualizace najde novou verzi, stáhne ji, ověří a před instalací uloží kolejiště.
