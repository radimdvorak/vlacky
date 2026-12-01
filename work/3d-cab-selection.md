# Přepínání kabin ve 3D

## Ovládání

- V nadhledu i kabině je dole obrázkové tlačítko. Otevře posuvnou nabídku aut, autobusů a lokomotiv v jejich skutečných barvách. Aktuální kabina má výrazný obrys, pořadí podle typu a vzniku vozidla se při jízdě nemění. Vagony se do nabídky nepřidávají.
- Výběr přejde přímo do nové kabiny, zavře nabídku a vrátí rozhlížení dopředu. Provoz se nepozastavuje. Ikona návratu pohledu dopředu zůstává vedle obrázkového tlačítka.
- Vedle obrázku vozidla je v kabině i nadhledu tlačítko rozjezdu/zastavení. Stojící vozidlo nabízí trojúhelník, rozjeté čtvereček; jde o ruční stav vozidla, ne okamžitou rychlost. Čekání v provozu proto nevybízí k vynucení jízdy. Autobus u zastávky nabízí odjezd. Tlačítko ovládá jen vybrané vozidlo, nemění směr vlaku ani globální pauzu. Vlaštovka pro pohled dopředu je v kabině vedle něj.
- Tažení v nabídce pouze posouvá obrázky. Dotyk mimo ni zavře nabídku a nepohne kamerou. Escape nejprve zavře nabídku. Horní tlačítka hry včetně pauzy fungují na první stisk; při pauze první dotyk pouze obnoví hraní.
- V nadhledu zůstává přímé ťuknutí na vozidlo; připojený vagon otevře lokomotivu. Nově se zachytí polohy vozidel při dopadu prstu a průsečík se vyhodnotí až po dokončení krátkého ťuknutí. Auto tak neujede zpod prstu před jeho zvednutím. Tažení a dva prsty tento výběr zruší. Zachovává se kontrola zakrytí stavbou.

## Rozsah a cena

- `scripts/view3d/cab_picker.gd` používá stávající 2D kresbu hraček, žádné další 3D viewporty ani kamerky. Tlačítka se vytvářejí jen při změně členství nebo barvy vozidel. Otevřená nabídka kontroluje změny nejvýše čtyřikrát za sekundu, zavřená se průběžně nepřestavuje.
- `vehicle_pick.gd` zachytí při dotyku pouze paprsek a transformace stávajících modelů. Průsečíky trojúhelníků se dál počítají jen u skutečného ťuknutí, nikoli při každém tažení kamery.
- Zmizelé vozidlo nelze zvolit ani přes dosud neuvolněné staré tlačítko. Výběr kabiny nemění vozidla ani ukládaný svět. Návrat do 2D nabídku skryje.
- Rozjezd/zastavení posílá příkaz přes `main.gd` do společné simulace. Při stisku se zachytí vozidlo a požadovaný příkaz, takže změna stavu před uvolněním neobrátí význam dotyku. Tažení, druhý prst, ztráta fokusu, přepnutí kabiny nebo odstranění vozidla akci zruší. Při pauze první dotyk jen obnoví hraní.

## Ověření rozjezdu/zastavení 2026-11-12

- Sada `view` prošla: 143 kontrol. Nové scénáře pokrývají rozjezd i zastavení vlaku, auta a autobusu, skutečný pohyb vlaku, společný stav, nezávislost ostatních vozidel, odjezd autobusu, čekání v provozu, nadhled, pauzu a zrušení či zastarání dotyku.
- Skutečný render přes Compatibility: trojúhelník i čtvereček v kabině, čtvereček v nadhledu a úzké okno 360 × 640. Tlačítka jsou oddělená a vejdou se do obrazu; PNG a logy jsou v systémovém temp.
- Na telefonu a tabletu zbývá zkusit velikost cíle a opakované přepínání vozidel za jízdy. Mobilní výkon touto kontrolou měřený nebyl.

## Ověření 2026-11-12

- Sada `view`: 94 kontrol, úspěch. Zahrnuje skutečně popojeté auto mezi stiskem a uvolněním (dotyk i myš), přepnutí vlak → auto → autobus, stálé obrázky při jízdě, zachování světa, odstraněné vozidlo, Escape, pauzu, ztrátu fokusu, dotykové posouvání plné nabídky a úzké rozložení.
- Skutečný render: kabina s otevřeným výběrem, přechod do auta a úzké okno. PNG a logy zůstávají v systémovém temp.
- Zbývá ověření na telefonu a tabletu: velikost cílů, posouvání seznamu při větším počtu vozidel, přímé ťuknutí na malé jedoucí auto, první dotyk při pauze a P95 s otevřenou nabídkou. Měření na PC nenahrazuje mobilní GPU.

- Diagnostický běh s "--verbose" ukázal u dřívějšího hlášení při ukončení WAV streamy a přehrávání, včetně sounds/bell.wav. Lokální úklid sady view nyní po uvolnění uzlů skutečně čeká 0,1 s na audio mixer; poslední dva běhy prošly čistě. Ostatní sady se touto změnou neupravují.
