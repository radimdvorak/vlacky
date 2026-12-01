# Plachetnice na potocích a přechod mezi potokem a jezerem

Volná plavba používá osu potoka a plošnou navigaci jezera. Jezero má jednu autonomní loďku, která může plout i obsluhovat mola. Další loďky z uloženého světa na něm zůstanou stát. Plavba pro cestující a s cestujícími zůstává na jezeře. Viz [boats-free-sailing.md](boats-free-sailing.md).

## Graf vodních cest

`scripts/stream_network.gd` rozdělí křivky potoka v koncích, ve spojích a průsečících, u tůněk a zábran. Protínající se úseky hledá v prostorovém indexu. Hrany ve stejném průsečíku sdílejí uzel. Konec potoka v jezeře se prodlouží podél tečny do bezpečné vody, včetně odstupu od mol. Jezerem se mezi ústími pluje po trase z `LakeNavigation`.

Graf má stejnou instanci, dokud se nezmění potoky, jezera, tůňky, mola nebo geometrie, která určuje paluby nad vodou. Obecná revize světa a revize vody pouze vyvolají kontrolu vstupů. Zatroubení, průběžný pohyb postaviček a náhled tahu potoka indexy úseků nemění. Výšky palub sdílí graf s 3D scénou přes `Infrastructure`.

## Obsazení a kontrola trupu

- `StreamTraffic` registruje loďky před prvním pohybem snímku. Po přechodu se registrace ihned aktualizuje. Úsek přijímá jeden směr, slepá větev má pro příjezdy zvenku jednoho držitele a v tůňce je jeden pruh na směr. Loďka před sebou nechává odstup. Vyhledání nejbližší loďky projde nejvýše osm záznamů a nevytváří slovník výsledku.
- Plánování ověřuje rezervaci celého jezera i průjezdnost každého ústí a spoje. Zakotvený trup drží společnou vodu v okruhu 92 jednotek. Průjezd se před vstupem ověří znovu. Po vypršení čekání před obsazeným jezerem se loďka v potoce otočí. Odplouvající jezerní loďka může následovat ve stejném směru loďku, která jí uvolňuje slepou větev.
- Loďky přenesené do téhož slepého úseku sjednotí směr. Kotvící loďka rozdělí úsek na samostatné části. Vedoucí loďka před výjezdem ověří rezervaci a při zablokování obrátí skupinu po časovém limitu. Na oboustranné slepé cestě určí směr při setkání poslední loďka v pořadí světa.
- Geometrická pojistka ověřuje posun i otočení nad skutečným konvexním obrysem z `BoatArt.OUTLINE`. Poloha, směr, oblouk a segment se přijmou až po kontrole ostatních trupů. Při splývání pruhů lze nejdřív nechat sousední loďku projet a příčný posun dokončit v dalším kroku. Během přenášení je pro zrušení úkonu chráněná i původní poloha.
- Loďka při sevřené otočce hledá místo na obě strany podél pruhu. Otočku po časovém limitu zruší a plánuje znovu. Na běžném konci potoka se plachetnice otáčí před špičkou s odstupem `TURN_BACK` (43,5 jednotky). Během otočky může trup bočně přesáhnout čtyřicet jednotek širokou vodu.

## Tůňka

Graf přidává dva uzly 60 jednotek po obou stranách středu. Voda je uprostřed široká 124 jednotek. Pruhy leží 30 jednotek od osy potoka a na dalších 40 jednotkách před tůňkou a za ní splývají s osou. Na rovném úseku mezi trupy zbývá přibližně 24 jednotek a od břehu 14. Stejný vzorkovaný oblouk a tečny používají pruhy a obrysy vody v 2D, 3D i v náhledu. Rozšířené konce poskytují místo přídi a zádi trupu. V zimě kreslí 2D a 3D led. Rákosí a lekníny používají existující 3D detaily podle vzdálenosti.

Tůňka s protijedoucí loďkou ponechá místo na vyčkání ve vlastním pruhu. Střed tůňky musí být nejméně 240 jednotek od spoje nebo vody jezera, aby se rozšířený břeh nepotkal s rezervovanou společnou vodou. Po změně potoka nebo jezera se tůňka znovu zkontroluje. Limit světa je 16 tůněk.

## Uložení a změny za chodu

- Formát v37 nese polohu, směr, stav plavby, oblouk, pruh a plánované úseky. Při obnovení se uložená poloha porovná s bodem a příčným posunem na aktuální geometrii. Starší poloha v pruhu vzdáleném 22 jednotek se načte ve stejném místě. Úseky plánu musí mít index segmentu, směr a navazující body v aktuálním grafu. Nekompatibilní plán se zahodí a loďka z platné polohy naplánuje nový.
- Starší svět s poškozeným záznamem trasy se načte s vynechanou trasou. Pokud svět obsahuje překryté trupy, pozdější loďka v pořadí dostane blízké volné místo. Přednost má volná voda.
- Změna grafu zahodí starý plán i rozehranou otočku a určí směr podle natočení trupu vzhledem k nové ose. Po odstranění pruhu se loďka vrátí na volnou osu. Když je osa obsazená nebo voda zmizela, loďka zastaví v poslední bezpečné poloze. Zima zmrazí polohu i příčný posun v pruhu. Po oblevě plavba pokračuje.

## Mosty

Výšky palub a plynulé nájezdy se odvozují z geometrie vody a cest také při načtení staršího světa. Formát uložení zůstává v37. V 3D stejný profil používají paluba a vozidla nebo chodci; zebry a prkenné přechody počítají stejný profil v `walkway_crossings.gd`. Jezero a suché přemostění mají původní profily. Podpěry kolejových a silničních mostů stojí mimo plavební prostor potoka.

- **Kolej nad potokem** (pod palubou jen potok): cíl 0,44, minimum 0,43, trám 0,12 (jinde 0,18), nájezd nejméně 140 jednotek, nejprudší místo kolem 13°. Spodek paluby je nejméně 0,43 − 0,12 = 0,31 nad terénem.
- **Silnice nad potokem:** 0,47, nájezd 115 (asi 17°). Za most nad potokem se počítá silnice, která most dostane: osa do 52 od osy potoka (polovina břehu 26 a polovina silnice 26), její trám pak zasahuje do vody. Podpora křižovatky si pamatuje nájezd mostu, ze kterého výška pochází; na nájezdu mostu nad potokem klesá také na 115. Zebra nevznikne na tomto delším nájezdu od zvednuté křižovatky.
- **Otevřený konec** blíž než 0,7 nájezdu: paluba zůstane rovná až ke konci a pod koncem stojí podpěra. Dál než 0,7 nájezdu se nájezd stlačí do zbývajícího místa (nejvýš asi 18°). Výjimky: u konce s depem nájezd končí u vrat depa (budova stojí na zemi) a konec napojený výhybkou doprostřed jiné koleje nájezd stlačí až k výhybce, aby paluba nevedla nad hlavní kolej. Přejezd mezi palubou a koncem rovný konec také ruší. Tyto strany nese span explicitním příznakem `grounded_before`/`grounded_after`.
- **Přejezd:** nový přejezd musí stát nejméně nájezd + 20 za koncem paluby (kolej 160, silnice 135 od okraje přejezdu), kontrola bere celé rozpětí mostu i samotnou palubu (paluba sahá dál od vody, než kde se přejezd mění v most). Platí i pro druhou silnici napojenou do existujícího přejezdu. Náběh k přejezdu se uplatní jen na nájezd, který k přejezdu opravdu dosahuje, takže se dva náběhy nenásobí. Ve starém světě s bližším přejezdem končí kolejový nájezd před asfaltem přejezdu (polovina 28), jinak 20 před středem a nejméně 60; asfalt zůstává rovný. Velmi blízký starý přejezd (40 za palubou) proto dává krátký nájezd kolem 70°, dřív to byla svislá stěna. Most nad potokem a zároveň nad silnicí, kolejí nebo jezerem zkrácení nemá a používá běžný náběh přejezdu.
- **Stavby v nájezdu:** stanice a depo se do nájezdu (rozpětí + `BridgeProfile.STATION_RAMP_CLEAR`, nyní 140; u mostu nad jezerem jeho delší nájezd 155) nepostaví, hra řekne proč. Potok se nenakreslí, pokud by nový nájezd zasáhl existující stanici, depo nebo přejezd. Jezírko hlídá stanice a depa (delším nájezdem mostu nad jezerem); přejezd u mostu nad jezerem dál používá běžný náběh přejezdu. Oprava trati, která by přivedla nájezd pod vlastní stanici nebo depo, se odmítne. Stávající stavby ve starém světě zůstanou. Ruční mosty nad suchem a zvednuté odbočky (podpory) tuto kontrolu nemají. Značka výhybky ve 3D bere výšku i sklon z koleje, na které výhybka leží (první port), takže sedí na nájezdu i na mostě nad jinou kolejí.
- **Vozidla** berou výšku a sklon ze dvou náprav změřených na modelech (vagon ±18, lokomotiva ±16,5, auto ±11,5, autobus ±18,6). U konce koleje se náprava ořízne a sklon počítá ze skutečné vzdálenosti náprav.
- Odbočka a oprava trati procházejí stejnou kontrolou tůňky a nových zábran jako nová kolej.

`StreamNetwork.deck_clears` ověřuje skutečnou výšku spodu paluby vůči nejvyššímu bodu přídě ve 3D (`BOAT_REACH`: trup 0,26 na hladině 0,019 s pohupováním 0,005) a požadované rezervě (0,02); test to ověřuje na skutečném modelu trupu i s náklonem. Při nedostatečné výšce graf ponechá zábranu. Změna koleje, silnice nebo lávky se vrátí zpět, pokud by nová zábrana zachytila loďku. Přízemní úsek (výška pod 0,01) se posuzuje jen podle skutečného povrchu (asfalt silnice 28, kolej 19, chodník čára) vůči vodě (20 od osy); šířku trámu mají jen zvednuté úseky. Silnice podél břehu dostane most nebo leží dost daleko, chodník podél břehu dostane lávku nebo vodu nezasahuje, takže ani jeden zábranu nedělá. Asfalt silnice nesmí zasáhnout břeh tůňky.

Světlá výška se měří v celé šířce paluby, která zasahuje do pruhu trupu. U šikmé lávky leží celý překryv nad plnou výškou. Jestliže dvě blízké lávky dohromady přesáhnou povolenou délku, mají samostatné nájezdy. Když jsou dva přechody tak blízko, že by nájezd některé z nich byl kratší než 12, lávka nevznikne: chodník zůstane přízemní a nad vodou vytvoří zábranu. Chodník bez lávky má pro plavbu výšku terénu, například u ústí do jezera. Koleje, silnice ani chodník nesmějí zasáhnout do břehu tůňky. Ve starém světě se taková stavba zachová, ale graf v tůňce zablokuje průjezd a most tam nedostane podpěru. Loďka, která v takové tůňce stojí, ztratí potok. Mírnější varianta (brát tůňku jako běžný úsek potoka bez pruhů s jednou loďkou) je zatím odložená: zasahuje do pruhů, rezervací a hlídání nových zábran tůňky při stavbě. Přejezd lze nově stavět až za nájezdem kolejového mostu přes potok.

Sklápění stěžně začne před zónou, ve které trup může dosáhnout pod palubu. Uvnitř zóny je stěžeň vždy úplně sklopený včetně kotvení, stavby mostu nad loďkou, načtení a pauzy. Po odplutí zpod paluby se stěžeň plynule zvedne.

Výkon na tabletu A7 je potřeba změřit ve skutečném provozu. Těsné konfigurace s kotvou nebo krátkými sousedními uzly omezují prostor k obratu.
